function criar_modelo_ecu(modo)
% Gera dois arquivos SLX genuinos no MATLAB local, sem compilar ou gravar.
% criar_modelo_ecu              : monta ECU e MIL
% criar_modelo_ecu('preparar')  : somente modelo hardware vazio
% criar_modelo_ecu('montar')    : monta modelo hardware vazio ja configurado e MIL
% Se as mascaras do Blockset exigirem IOC, use preparar, vincule IOC e montar.
if nargin==0, modo='montar'; end
assert(any(strcmp(modo,{'preparar','montar'})), 'Modo invalido.');
root = fileparts(mfilename('fullpath'));
addpath(root);
cd(root);
load_system('simulink');
load_system('stm32g4xxblockslib');
mdl='GX160_ECU_STM32'; mil='GX160_ECU_MIL';
modelFile=fullfile(root,[mdl '.slx']);
if ~bdIsLoaded(mdl)
    if isfile(modelFile), load_system(modelFile); else, new_system(mdl); end
end
if isempty(find_system(mdl,'SearchDepth',1,'Type','Block'))
    if ~strcmp(get_param(mdl,'SystemTargetFile'),'ert.tlc')
        set_param(mdl,'SystemTargetFile','ert.tlc');
    end
    if ~strcmp(get_param(mdl,'HardwareBoard'),'STM32G4xx Based')
        set_param(mdl,'HardwareBoard','STM32G4xx Based');
    end
    set_param(mdl,'SolverType','Fixed-step','Solver','FixedStepDiscrete', ...
        'FixedStep','0.001','StopTime','inf','GenCodeOnly','off', ...
        'TargetLang','C');
    % Custom code is for generated target only. Keep this folder local/ASCII.
    set_param(mdl,'CustomInclude',['"' root '"'], ...
        'CustomSource','ecu_injector.c');
    save_system(mdl,modelFile);
else
    error(['Modelo hardware ja possui blocos. Para preservar seu trabalho, ' ...
        'o gerador nao sobrescreve modelos montados. Use uma pasta nova.']);
end
open_system(mdl);
if strcmp(modo,'preparar')
    disp('Modelo vazio criado. Vincule o IOC, selecione Build e execute criar_modelo_ecu(''montar'').');
    return;
end
try
    montarHardware(mdl,root);
    save_system(mdl,modelFile);
catch ME
    % Roll back only the in-memory model created from the saved empty shell.
    % The user's saved IOC/settings remain on disk.
    close_system(mdl,0);
    load_system(modelFile);
    open_system(mdl);
    fprintf(2,'Montagem interrompida. Confira IOC/versao do Blockset e tente montar novamente.\n');
    rethrow(ME);
end
if isfile(fullfile(root,[mil '.slx'])) || bdIsLoaded(mil)
    warning('Modelo MIL ja existe; nao sera sobrescrito.');
else
    new_system(mil);
    set_param(mil,'SolverType','Fixed-step','Solver','FixedStepDiscrete', ...
        'FixedStep','0.001','StopTime','1');
    montarMIL(mil,mdl,root);
    save_system(mil,fullfile(root,[mil '.slx']));
end
open_system(mdl);
fprintf('\nSLX hardware: %s\nSLX MIL: %s\n',modelFile,fullfile(root,[mil '.slx']));
fprintf('ATENCAO: ECU_ARM=false; vincule IOC e selecione Build manualmente. Nao conecte combustivel.\n');
end

function montarHardware(mdl,root)
lib='stm32g4xxblockslib/';
add_block([lib 'Analog to Digital Converter'],[mdl '/ADC2 PA6 TPS'], ...
    'Position',[35 55 200 125]);
adc=[mdl '/ADC2 PA6 TPS'];
% Configure the module first, since mask options can depend on the module.
set_param(adc,'ADCModule','ADC2');
setRegularGroup(adc);
set_param(adc,'TriggerMode','Trigger and read');
set_param(adc,'NumberOfConversions','1');
set_param(adc,'OutputStatus','on');
set_param(adc,'SampleTime','0.001');
add_block([lib 'Timer Capture'],[mdl '/TIM2 CH1 PA0 Hall'], ...
    'Position',[35 175 200 250]);
set_param([mdl '/TIM2 CH1 PA0 Hall'],'TimerModule','TIM2','SelectedChannel','CH1', ...
    'CaptureLength','1','OutputOverrunStatus','on','SampleTime','0.001');
add_block([lib 'Timer'],[mdl '/TIM2 Counter'], 'Position',[35 290 200 335]);
set_param([mdl '/TIM2 Counter'],'TimerModule','TIM2','SampleTime','0.001');
montarCore(mdl,root);
fn(mdl,'PA8 TIM1 One Pulse','ecu_pa8.m',[690 50 860 155],root);
wire(mdl,'ADC2 PA6 TPS/1','Controle Alpha-N/1','adc_counts');
wire(mdl,'ADC2 PA6 TPS/2','Controle Alpha-N/2','adc_status');
wire(mdl,'TIM2 CH1 PA0 Hall/1','Controle Alpha-N/3','capture_us');
wire(mdl,'TIM2 CH1 PA0 Hall/2','Controle Alpha-N/4','capture_overrun');
wire(mdl,'TIM2 Counter/1','Controle Alpha-N/5','counter_us');
wire(mdl,'Controle Alpha-N/1','PA8 TIM1 One Pulse/1','inj_enable');
wire(mdl,'Controle Alpha-N/2','PA8 TIM1 One Pulse/2','inj_fire');
wire(mdl,'Controle Alpha-N/3','PA8 TIM1 One Pulse/3','pulse_us');
% Root outports expose diagnostic signals; no GPIO or serial side effects.
outputs={'RPM','TPS_pct','RPM_diag','TPS_valid','INJ_enable','INJ_fire','INJ_width_us','TIM1_status'};
sources={'Controle Alpha-N/4','Controle Alpha-N/5','Controle Alpha-N/6','Controle Alpha-N/7', ...
    'Controle Alpha-N/1','Controle Alpha-N/2','Controle Alpha-N/3','PA8 TIM1 One Pulse/1'};
for k=1:numel(outputs)
    outport(mdl,outputs{k},k,[990 45+45*k 1020 65+45*k]);
    wire(mdl,sources{k},[outputs{k} '/1'],'');
end
annot(mdl,'GX160 | ADC2 PA6 + TIM2 PA0 | TIM1 PA8 | ARM=false by default',[35 5]);
annot(mdl,'No pump or ignition control. Bench only; calibration is illustrative.',[355 420]);
carregar_calibracao(mdl);
end


function setRegularGroup(adc)
% Accept only regular conversion; never fall back to injected conversion.
p=get_param(adc,'DialogParameters');
options={};
if isfield(p,'ConversionGroup') && isfield(p.ConversionGroup,'Enum')
    options=p.ConversionGroup.Enum;
end
candidates={'Regular','Regular group'};
for k=1:numel(options)
    opt=char(options{k});
    if any(strcmpi(strtrim(opt),candidates))
        candidates=[{opt},candidates]; %#ok<AGROW>
    end
end
candidates=unique(candidates,'stable');
current=get_param(adc,'ConversionGroup');
if any(strcmpi(strtrim(current),candidates))
    fprintf('ADC ConversionGroup: %s (existing)\n',current);
    return;
end
messages=cell(1,numel(candidates));
for k=1:numel(candidates)
    try
        set_param(adc,'ConversionGroup',candidates{k});
        actual=get_param(adc,'ConversionGroup');
        assert(any(strcmpi(strtrim(actual),candidates)), ...
            'ADC group is not regular.');
        fprintf('ADC ConversionGroup: %s\n',actual);
        return;
    catch ME
        messages{k}=sprintf('%s: %s',candidates{k},ME.message);
    end
end
fprintf(2,'ConversionGroup options reported by Blockset:\n');
disp(options);
error('ECU:ADCConversionGroup', ...
    'Cannot select regular ADC conversion. %s',strjoin(messages,' | '));
end

function montarMIL(mdl,hardware,root)
add_block([hardware '/Controle Alpha-N'],[mdl '/Controle Alpha-N'], ...
    'Position',[315 55 590 360]);
carregar_calibracao(mdl);
inputs={'ADC_counts','ADC_status','Capture_us','Capture_overrun','Counter_us'};
types={'uint16','uint16','uint32','uint8','uint32'};
for k=1:numel(inputs)
    inport(mdl,inputs{k},k,[50 55+60*k 80 75+60*k],types{k});
    wire(mdl,[inputs{k} '/1'],sprintf('Controle Alpha-N/%d',k),'');
end
outputs={'INJ_enable','INJ_fire','INJ_width_us','RPM','TPS_pct','RPM_diag','TPS_valid'};
for k=1:numel(outputs)
    outport(mdl,outputs{k},k,[760 30+45*k 790 50+45*k]);
    wire(mdl,sprintf('Controle Alpha-N/%d',k),[outputs{k} '/1'],'');
end
annot(mdl,'MIL: samples emulate ADC counts and TIM2 capture/current count, not the physical PA8 waveform.',[35 5]);
end

function montarCore(mdl,root)
s=[mdl '/Controle Alpha-N'];
add_block('built-in/Subsystem',s,'Position',[315 55 580 360]);
Simulink.SubSystem.deleteContents(s);
ins={'ADC_counts','ADC_status','Capture_us','Capture_overrun','Counter_us'};
types={'uint16','uint16','uint32','uint8','uint32'};
for k=1:5
    inport(s,ins{k},k,[35 35+55*k 65 55+55*k],types{k});
end
constant(s,'TPS calibration','ECU_TPS_CFG',[100 30 205 60]);
constant(s,'RPM calibration','ECU_RPM_CFG',[100 350 205 380]);
constant(s,'Pulse calibration','ECU_PW_CFG',[500 320 625 350]);
constant(s,'Manual ARM - default OFF','ECU_ARM',[500 375 625 405]);
fn(s,'TPS filter and validity','ecu_tps.m',[255 45 435 145],root);
fn(s,'RPM and revolution event','ecu_rpm.m',[255 190 435 310],root);
add_block('simulink/Lookup Tables/2-D Lookup Table',[s '/Alpha-N map us per cycle'], ...
    'Position',[500 75 630 145], ...
    'BreakpointsForDimension1','ECU_TPS_BP', ...
    'BreakpointsForDimension2','ECU_RPM_BP','Table','ECU_MAP_US', ...
    'ExtrapMethod','Clip');
fn(s,'Injection permission and width','ecu_fuel.m',[720 100 900 290],root);
wire(s,'ADC_counts/1','TPS filter and validity/1','');
wire(s,'ADC_status/1','TPS filter and validity/2','');
wire(s,'TPS calibration/1','TPS filter and validity/3','');
wire(s,'Capture_us/1','RPM and revolution event/1','');
wire(s,'Capture_overrun/1','RPM and revolution event/2','');
wire(s,'Counter_us/1','RPM and revolution event/3','');
wire(s,'RPM calibration/1','RPM and revolution event/4','');
wire(s,'TPS filter and validity/1','Alpha-N map us per cycle/1','TPS_pct');
wire(s,'RPM and revolution event/1','Alpha-N map us per cycle/2','rpm');
wire(s,'Alpha-N map us per cycle/1','Injection permission and width/1','map_us_cycle');
wire(s,'TPS filter and validity/2','Injection permission and width/2','tps_ok');
wire(s,'RPM and revolution event/2','Injection permission and width/3','rpm_ok');
wire(s,'RPM and revolution event/3','Injection permission and width/4','new_rev');
wire(s,'RPM and revolution event/4','Injection permission and width/5','period_rev_us');
wire(s,'Manual ARM - default OFF/1','Injection permission and width/6','');
wire(s,'Pulse calibration/1','Injection permission and width/7','');
outs={'enable','fire','width_us','RPM','TPS_pct','RPM_diag','TPS_valid'};
src={'Injection permission and width/1','Injection permission and width/2', ...
    'Injection permission and width/3','RPM and revolution event/1', ...
    'TPS filter and validity/1','RPM and revolution event/5','TPS filter and validity/2'};
for k=1:numel(outs)
    outport(s,outs{k},k,[1050 30+55*k 1080 50+55*k]);
    wire(s,src{k},[outs{k} '/1'],'');
end
annot(s,'Map: rows TPS (%) / columns RPM; effective total fuel time per 720 deg cycle (us).',[460 5]);
end

function fn(sys,name,file,pos,root)
b=[sys '/' name];
add_block('simulink/User-Defined Functions/MATLAB Function',b,'Position',pos);
r=sfroot;
ch=find(r,'-isa','Stateflow.EMChart','Path',b);
assert(isscalar(ch),'MATLAB Function chart not found: %s',b);
ch.Script=fileread(fullfile(root,file));
end
function constant(sys,name,value,pos)
add_block('simulink/Sources/Constant',[sys '/' name], ...
    'Value',value,'SampleTime','0.001','Position',pos);
end
function inport(sys,name,k,pos,typ)
add_block('built-in/Inport',[sys '/' name],'Port',num2str(k), ...
    'OutDataTypeStr',typ,'PortDimensions','1','SampleTime','0.001','Position',pos);
end
function outport(sys,name,k,pos)
add_block('built-in/Outport',[sys '/' name],'Port',num2str(k),'Position',pos);
end
function wire(sys,src,dst,label)
h=add_line(sys,src,dst,'autorouting','on');
if ~isempty(label), set_param(h,'Name',label); end
end
function annot(sys,str,pos)
a=Simulink.Annotation(sys,str); a.Position=pos;
end
