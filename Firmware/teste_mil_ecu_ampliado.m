function relatorio = teste_mil_ecu_ampliado(mostrarFiguras)
% CAMPANHA MIL GX160 - usa o SLX existente, sem reconstruir ou gravar a ECU.
% Uso: teste_mil_ecu_ampliado          (figuras abertas + arquivos)
%      teste_mil_ecu_ampliado(false)   (arquivos, sem janelas)
% Requer GX160_ECU_MIL.slx criado pelo gerador original. MATLAB R2026a.
% ARM e alteracoes de calibracao sao locais a cada SimulationInput.
% Nenhum teste demonstra a forma de onda eletrica real de PA8.
if nargin < 1, mostrarFiguras = true; end
validateattributes(mostrarFiguras,{'logical'},{'scalar'});
root = fileparts(mfilename('fullpath'));
mdl = 'GX160_ECU_MIL';
modelFile = fullfile(root,[mdl '.slx']);
assert(isfile(modelFile),'Coloque este script ao lado de GX160_ECU_MIL.slx.');
addpath(root);
if bdIsLoaded(mdl)
    assert(strcmpi(get_param(mdl,'FileName'),modelFile), ...
        'Feche a outra copia de GX160_ECU_MIL antes de executar.');
    assert(strcmp(get_param(mdl,'Dirty'),'off'), ...
        'Salve ou descarte as alteracoes do modelo MIL antes de testar.');
else
    load_system(modelFile);
end
% Ler a calibracao realmente armazenada no modelo (nao a do arquivo .m).
w = get_param(mdl,'ModelWorkspace');
vars = {'ECU_TPS_CFG','ECU_RPM_CFG','ECU_TPS_BP','ECU_RPM_BP', ...
        'ECU_MAP_US','ECU_PW_CFG','ECU_ARM'};
for k=1:numel(vars), c.(vars{k})=getVariable(w,vars{k}); end
assert(numel(c.ECU_RPM_CFG)==5 && c.ECU_RPM_CFG(1)==1, ...
    'Campanha preparada para 1 captura/revolucao. Ajuste os ensaios se mudar PPR.');
assert(c.ECU_RPM_CFG(2)==120 && c.ECU_RPM_CFG(3)==3900 && ...
    c.ECU_RPM_CFG(4)==500000 && c.ECU_RPM_CFG(5)>=1000, ...
    'Ensaios temporais usam os limites RPM originais (120,3900,500000 us).');
assert(numel(c.ECU_TPS_CFG)==5 && abs(diff(c.ECU_TPS_CFG(1:2)))>=100 && ...
    all(c.ECU_TPS_CFG(1:2)>=c.ECU_TPS_CFG(3)) && ...
    all(c.ECU_TPS_CFG(1:2)<=c.ECU_TPS_CFG(4)) && ...
    c.ECU_TPS_CFG(5)>0 && c.ECU_TPS_CFG(5)<=1, 'Calibracao TPS invalida.');
assert(c.ECU_TPS_CFG(3)>0 || c.ECU_TPS_CFG(4)<4095, ...
    'Sem faixa ADC fora dos limites para induzir falha.');
assert(all(diff(c.ECU_TPS_BP)>0) && all(diff(c.ECU_RPM_BP)>0) && ...
    isequal(size(c.ECU_MAP_US),[numel(c.ECU_TPS_BP),numel(c.ECU_RPM_BP)]) && ...
    all(isfinite(c.ECU_MAP_US(:))), 'Mapa Alpha-N invalido.');
assert(numel(c.ECU_PW_CFG)==4 && c.ECU_PW_CFG(1)>=0 && ...
    c.ECU_PW_CFG(2)>0 && c.ECU_PW_CFG(3)>=c.ECU_PW_CFG(2) && ...
    c.ECU_PW_CFG(4)>0 && c.ECU_PW_CFG(4)<=0.5, 'Calibracao PW invalida.');
assert(strcmp(get_param(mdl,'SolverType'),'Fixed-step') && ...
    abs(str2double(get_param(mdl,'FixedStep'))-0.001)<1e-12, ...
    'Campanha requer passo fixo de 1 ms.');
% Conferir contrato de portas antes de interpretar indices de yout.
nomesIn = {'ADC_counts','ADC_status','Capture_us','Capture_overrun','Counter_us'};
nomesOut = {'INJ_enable','INJ_fire','INJ_width_us','RPM','TPS_pct','RPM_diag','TPS_valid'};
verificarPortas(mdl,'Inport',nomesIn);
verificarPortas(mdl,'Outport',nomesOut);

outdir = fullfile(root,'results',['MIL_' char(datetime('now','Format','yyyyMMdd_HHmmss_SSS'))]);
mkdir(outdir);
save(fullfile(outdir,'calibracao_modelo.mat'),'c');
writematrix(c.ECU_MAP_US,fullfile(outdir,'mapa_alpha_n_us_ciclo.csv'));
% CSV com eixos explicitos, alem da matriz numerica acima.
[rg,tg]=meshgrid(c.ECU_RPM_BP,c.ECU_TPS_BP);
writetable(table(tg(:),rg(:),c.ECU_MAP_US(:), ...
    'VariableNames',{'TPS_pct','RPM','Mapa_us_ciclo'}),fullfile(outdir,'mapa_com_eixos.csv'));
S=cenarios(c);
relatorio=novoRelatorio();
fprintf('\nGX160 - campanha MIL: %d cenarios\n%s\n',numel(S),outdir);
for k=1:numel(S)
    s=S(k);
    fprintf('\n[%02d/%02d] %s\n',k,numel(S),s.nome);
    try
        d=simular(mdl,s,nomesIn);
        ref=referenciaPW(d,s,c);
        d.PW_ref_us=ref.pw;
        d.Mapa_ref_us_ciclo=ref.map;
        d.Nova_captura=ref.event;
        d.Permissao_ref=ref.enable;
        writetable(d,fullfile(outdir,[s.id '_dados.csv']));
        r=validar(s,d,c,ref);
        relatorio=[relatorio;r]; %#ok<AGROW>
        fprintf('  %d PASS / %d FAIL\n',sum(r.Status=="PASS"),sum(r.Status=="FAIL"));
        try
            plotarCenario(s,d,outdir,mostrarFiguras);
        catch MEplot
            relatorio=[relatorio;linha(s.id,'Exportacao grafica','Figura PNG/FIG',MEplot.message,"ERROR")]; %#ok<AGROW>
        end
    catch ME
        relatorio=[relatorio;linha(s.id,'Execucao do ensaio','Simulacao e analise completas',ME.message,"ERROR")]; %#ok<AGROW>
        fprintf(2,'  ERROR: %s\n',ME.message);
        fid=fopen(fullfile(outdir,[s.id '_erro.txt']),'w');
        if fid>=0, fprintf(fid,'%s\n',getReport(ME,'extended','hyperlinks','off')); fclose(fid); end
    end
    % Salva incrementalmente, inclusive se um ensaio falhar.
    writetable(relatorio,fullfile(outdir,'relatorio_mil.csv'));
end
try
    plotarMapa(c,outdir,mostrarFiguras);
catch ME
    relatorio=[relatorio;linha('MAPA','Exportacao grafica','Superficie PNG/FIG',ME.message,"ERROR")];
end
writetable(relatorio,fullfile(outdir,'relatorio_mil.csv'));
ids=unique(relatorio.Cenario,'stable');
resumo=table(ids,zeros(numel(ids),1),zeros(numel(ids),1),zeros(numel(ids),1), ...
    strings(numel(ids),1),'VariableNames',{'Cenario','PASS','FAIL','ERROR','Resultado'});
for k=1:numel(ids)
    ix=relatorio.Cenario==ids(k);
    resumo.PASS(k)=sum(relatorio.Status(ix)=="PASS");
    resumo.FAIL(k)=sum(relatorio.Status(ix)=="FAIL");
    resumo.ERROR(k)=sum(relatorio.Status(ix)=="ERROR");
    if resumo.ERROR(k)>0, resumo.Resultado(k)="ERROR";
    elseif resumo.FAIL(k)>0, resumo.Resultado(k)="FAIL";
    else, resumo.Resultado(k)="PASS"; end
end
writetable(resumo,fullfile(outdir,'resumo_mil.csv'));
save(fullfile(outdir,'relatorio_mil.mat'),'relatorio','resumo','c');
disp(resumo);
fprintf('\nResultados: %s\n',outdir);
fprintf('Total: %d PASS, %d FAIL, %d ERROR (criterios individuais).\n', ...
    sum(relatorio.Status=="PASS"),sum(relatorio.Status=="FAIL"),sum(relatorio.Status=="ERROR"));
if any(relatorio.Status~="PASS")
    warning('ECU:MILNaoAprovado','Campanha nao integralmente aprovada. Consulte relatorio_mil.csv.');
else
    fprintf('PASS MIL: todos os criterios da campanha foram satisfeitos.\n');
end
fprintf('ECU_ARM do modelo MIL (original): %d. Nenhum firmware foi compilado ou gravado.\n',logical(c.ECU_ARM));
end

function verificarPortas(mdl,tipo,nomes)
b=find_system(mdl,'SearchDepth',1,'BlockType',tipo);
assert(numel(b)==numel(nomes),'Quantidade de portas %s diferente do modelo original.',tipo);
for k=1:numel(b)
    p=str2double(get_param(b{k},'Port'));
    assert(p>=1 && p<=numel(nomes) && strcmp(get_param(b{k},'Name'),nomes{p}), ...
        'Porta %s inesperada: %s',tipo,b{k});
end
end

function S=cenarios(c)
% Tempo em segundos; timestamps de captura e contador em microssegundos.
% A ultima captura fica retida em CCR, como ocorre no timer real.
per=16667;
base=50000:per:450000;
s=sinal('01_nominal','Regime nominal - 3600 RPM e TPS 50%',1,c,50,50000:per:990000,0);
S=s;
s=sinal('02_desarmada','ECU desarmada - sensores validos',1,c,50,50000:per:990000,0);
s.arm=false; S(end+1)=s;
s=sinal('03_tps_falha_hall','Falha TPS, recuperacao e perda Hall (teste original)',1,c,50,base,0);
s.adc(s.t>=0.24 & s.t<0.30)=adcInvalido(c); S(end+1)=s;
% Varredura em patamares. Tempo de acomodacao aumenta se alpha diminuir.
settle=max(0.15,ceil(log(1e-5)/log(max(1-c.ECU_TPS_CFG(5),eps)))*0.001+0.02);
dwell=ceil((settle+0.10)*1000)/1000;
levels=0:10:100; stop=numel(levels)*dwell;
s=sinal('04_tps_varredura','Varredura TPS - 0 a 100%',stop,c,0,50000:per:round((stop-0.005)*1e6),0);
s.tpsCmd=levels(min(numel(levels),floor((s.t+1e-10)/dwell)+1)); s.tpsCmd=s.tpsCmd(:);
s.adc=countsTPS(s.tpsCmd,c); s.patamares=[(0:numel(levels)-1)'*dwell, (1:numel(levels))'*dwell,levels(:)]; S(end+1)=s;
stop=max(0.8,0.25+settle+0.1);
s=sinal('05_tps_degrau','Degrau TPS - 10 a 80%',stop,c,10,50000:per:round((stop-0.005)*1e6),0);
s.tpsCmd(s.t>=0.25)=80; s.adc=countsTPS(s.tpsCmd,c); S(end+1)=s;
% Patamares de RPM, longos o suficiente para sincronizacao em 120 RPM.
levels=[120 300 1000 2000 3000 3600 3900]; a=0; e=[]; pat=zeros(numel(levels),3);
for j=1:numel(levels)
    p=ceil(60e6/levels(j)); dur=max(0.5,4*p/1e6+0.15);
    b=a+ceil(dur*1000)/1000;
    e=[e, round(a*1e6)+20000:p:round(b*1e6)-1000]; %#ok<AGROW>
    pat(j,:)=[a b levels(j)]; a=b;
end
s=sinal('06_rpm_varredura','Varredura RPM - 120 a 3900 RPM',a,c,50,e,0);
s.patamares=pat;
for j=1:size(pat,1), s.rpmCmd(s.t>=pat(j,1) & s.t<=pat(j,2))=pat(j,3); end
S(end+1)=s;
% Ponto deliberadamente fora dos nos dos dois eixos originais.
p=ceil(60e6/1750);
s=sinal('07_interpolacao','Interpolacao Alpha-N - TPS 42%, 1750 RPM',0.8,c,42,50000:p:790000,0);
s.rpmCmd(:)=1750; S(end+1)=s;
% 6000 RPM durante a falha; depois retorno a 3600 RPM.
e1=50000:per:240000; e2=(e1(end)+10000):10000:450000; e3=(e2(end)+per):per:790000;
s=sinal('08_sobrerrotacao','Sobrerrotacao - 3600 / 6000 / 3600 RPM',0.8,c,50,[e1 e2 e3],0);
s.janela=[(e1(end)+10000)/1e6, e2(end)/1e6];
s.rpmCmd(:)=3600; s.rpmCmd(s.t>=s.janela(1) & s.t<=s.janela(2))=6000; S(end+1)=s;
s=sinal('09_overflow_tim2','Overflow do contador TIM2 (32 bits)',0.5,c,50,50000:per:490000,2^32-100500); S(end+1)=s;
s=sinal('10_overrun','Overrun de captura e nova sincronizacao',0.8,c,50,50000:per:790000,0);
[~,j]=min(abs(s.t-0.25)); s.overrun(j)=uint8(1); S(end+1)=s;
s=sinal('11_adc_status','Erro de conversao ADC e recuperacao',0.8,c,50,50000:per:790000,0);
s.status(s.t>=0.24 & s.t<0.30)=uint16(1); S(end+1)=s;
s=sinal('12_sem_hall','Ausencia completa de sinal Hall',0.8,c,50,[],0); S(end+1)=s;
% Limites PW: apenas override local. Escolher limites que rejeitem o mapa
% nominal mesmo se ele tiver sido recalibrado.
nom=interp2(c.ECU_RPM_BP,c.ECU_TPS_BP,c.ECU_MAP_US, ...
    min(max(60e6/per,min(c.ECU_RPM_BP)),max(c.ECU_RPM_BP)), ...
    min(max(tpsReal(countsTPS(50,c),c),min(c.ECU_TPS_BP)),max(c.ECU_TPS_BP)),'linear');
nom=0.5*nom+c.ECU_PW_CFG(1);
assert(isfinite(nom) && nom>2,'Mapa nominal nao permite ensaio dos limites PW.');
s=sinal('13_pw_max','Rejeicao por largura de pulso maxima',0.5,c,50,50000:per:490000,0);
s.pwCfg(3)=floor(nom/2); s.pwCfg(2)=min(s.pwCfg(2),s.pwCfg(3)); S(end+1)=s;
s=sinal('14_pw_min','Rejeicao por largura de pulso minima',0.5,c,50,50000:per:490000,0);
s.pwCfg(2)=ceil(nom+100); s.pwCfg(3)=max(s.pwCfg(3),s.pwCfg(2)); S(end+1)=s;
end

function s=sinal(id,nome,stop,c,tps,edges,offset)
s.id=id; s.nome=nome; s.t=(0:0.001:stop+1e-10)'; N=numel(s.t);
s.tpsCmd=repmat(tps,N,1); s.adc=countsTPS(s.tpsCmd,c);
s.status=zeros(N,1,'uint16'); s.overrun=zeros(N,1,'uint8');
s.arm=true; s.pwCfg=c.ECU_PW_CFG; s.patamares=[]; s.janela=[];
s.rpmCmd=nan(N,1);
if ~isempty(edges), s.rpmCmd(:)=3600; end
if strcmp(id,'12_sem_hall'), s.rpmCmd(:)=0; end
% Modulo explicito: cast direto para uint32 saturaria no overflow.
raw=round(s.t*1e6); s.counter=uint32(mod(raw+offset,2^32));
s.capture=zeros(N,1,'uint32'); j=1; last=uint32(0);
for k=1:N
    while j<=numel(edges) && raw(k)>=edges(j)
        last=uint32(mod(edges(j)+offset,2^32)); j=j+1;
    end
    s.capture(k)=last;
end
if strcmp(id,'03_tps_falha_hall'), s.rpmCmd(s.t>edges(end)/1e6)=0; end
end

function x=countsTPS(p,c)
x=uint16(round(c.ECU_TPS_CFG(1)+(c.ECU_TPS_CFG(2)-c.ECU_TPS_CFG(1))*p/100));
end
function p=tpsReal(x,c)
p=min(100,max(0,100*(double(x)-c.ECU_TPS_CFG(1))/(c.ECU_TPS_CFG(2)-c.ECU_TPS_CFG(1))));
end
function x=adcInvalido(c)
if c.ECU_TPS_CFG(4)<4095, x=uint16(4095); else, x=uint16(0); end
end

function d=simular(mdl,s,nomes)
v={s.adc,s.status,s.capture,s.overrun,s.counter};
ds=Simulink.SimulationData.Dataset;
for k=1:numel(v)
    ts=timeseries(v{k},s.t); ts=setinterpmethod(ts,'zoh');
    ds=ds.addElement(ts,nomes{k});
end
si=Simulink.SimulationInput(mdl);
si=si.setExternalInput(ds);
si=si.setModelParameter('StopTime',sprintf('%.9f',s.t(end)), ...
    'SaveOutput','on','OutputSaveName','yout','SaveFormat','Dataset', ...
    'SimulationMode','normal','ReturnWorkspaceOutputs','on');
si=si.setVariable('ECU_ARM',s.arm,'Workspace',mdl);
si=si.setVariable('ECU_PW_CFG',s.pwCfg,'Workspace',mdl);
b=sim(si); y=b.yout;
assert(numElements(y)==7,'Esperadas sete saidas no Dataset yout.');
Y=zeros(numel(s.t),7);
for k=1:7
    el=y.getElement(k); ts=el.Values;
    assert(numel(ts.Time)==numel(s.t) && max(abs(ts.Time(:)-s.t))<1e-8 && ...
        numel(ts.Data)==numel(s.t),'Saida %d nao corresponde a grade de 1 ms.',k);
    Y(:,k)=double(ts.Data(:));
end
d=table(s.t,s.tpsCmd,s.rpmCmd,s.adc,s.status,s.capture,s.overrun,s.counter, ...
    repmat(s.arm,numel(s.t),1),Y(:,1),Y(:,2),Y(:,3),Y(:,4),Y(:,5),Y(:,6),Y(:,7), ...
    'VariableNames',{'Tempo_s','TPS_cmd_pct','RPM_cmd','ADC_counts','ADC_status', ...
    'Capture_us','Capture_overrun','Counter_us','ARM','INJ_enable','INJ_fire', ...
    'INJ_width_us','RPM','TPS_pct','RPM_diag','TPS_valid'});
end

function r=referenciaPW(d,s,c)
% Oraculo independente da Lookup Table/ecu_fuel: usa interp2 e a especificacao.
% Entradas sao RPM/TPS medidos; ensaios especificos verificam esses sensores.
a=min(max(d.TPS_pct,min(c.ECU_TPS_BP)),max(c.ECU_TPS_BP));
b=min(max(d.RPM,min(c.ECU_RPM_BP)),max(c.ECU_RPM_BP));
r.map=interp2(c.ECU_RPM_BP,c.ECU_TPS_BP,c.ECU_MAP_US,b,a,'linear');
r.map=r.map(:);
p=inf(height(d),1); ix=d.RPM>0; p(ix)=60e6./d.RPM(ix);
lim=min(5000,min(s.pwCfg(3),s.pwCfg(4)*p));
w=0.5*r.map+s.pwCfg(1);
r.enable=s.arm & d.TPS_valid==1 & d.RPM_diag==0 & d.RPM>0 & ...
    isfinite(r.map) & r.map>0 & w>=s.pwCfg(2) & w<=lim;
r.pw=zeros(height(d),1); r.pw(r.enable)=round(w(r.enable));
r.event=[false;diff(double(d.Capture_us))~=0];
% Sintetizamos uma unica captura/rev, sempre lida dentro do limite de idade.
r.fire=r.enable & r.event;
end

function R=validar(s,d,c,r)
R=novoRelatorio(); t=d.Tempo_s; fire=d.INJ_fire~=0; en=d.INJ_enable~=0;
% Criterios universais, inclusive quando nao ha nenhum pulso.
check('Saidas finitas e flags binarias','Sem NaN/Inf; flags 0 ou 1', ...
    'Validacao de todas as amostras',all(isfinite([d.RPM;d.TPS_pct;d.INJ_width_us])) && ...
    all(ismember([d.INJ_enable;d.INJ_fire;d.TPS_valid],[0 1])));
check('Permissao de injecao','Igual a referencia em todas as amostras', ...
    sprintf('%d divergencias',nnz(en~=r.enable)),all(en==r.enable));
err=max(abs(d.INJ_width_us-r.pw));
check('Largura calculada (Alpha-N + dead time)','Erro <= 1 us',sprintf('%.6g us',err),err<=1);
check('Pedido de pulso por captura valida','Zero divergencias', ...
    sprintf('%d divergencias',nnz(fire~=r.fire)),all(fire==r.fire));
check('Inibicao quando desabilitada','PW=0 e fire=0 quando enable=0', ...
    sprintf('%d violacoes',nnz(~en & (fire | d.INJ_width_us~=0))), ...
    ~any(~en & (fire | d.INJ_width_us~=0)));
check('Limite absoluto do pulso','0 <= PW <= 5000 us', ...
    sprintf('max %.0f us',max(d.INJ_width_us)),all(d.INJ_width_us>=0 & d.INJ_width_us<=5000));
% Referencia temporal independente do TPS: closed form por recorrencia, sem chamar ecu_tps.
valid=d.ADC_status==0 & double(d.ADC_counts)>=c.ECU_TPS_CFG(3) & double(d.ADC_counts)<=c.ECU_TPS_CFG(4);
x=tpsReal(d.ADC_counts,c); expected=zeros(height(d),1); prev=false;
for j=1:height(d)
    if valid(j)
        if ~prev, expected(j)=x(j); else, expected(j)=expected(j-1)+c.ECU_TPS_CFG(5)*(x(j)-expected(j-1)); end
    end
    prev=valid(j);
end
err=max(abs(d.TPS_pct-expected));
check('Filtro TPS e validade','Erro <= 1e-6 ponto percentual; flag exata', ...
    sprintf('%.6g pp; %d flags diferentes',err,nnz(logical(d.TPS_valid)~=valid)), ...
    err<=1e-6 && all(logical(d.TPS_valid)==valid));

switch s.id
    case '01_nominal'
        ix=t>=0.10 & t<=0.95;
        rpmCheck(ix,3600,'Rotacao nominal');
        check('Sincronizacao inicial','Nenhum pulso antes de 0.083 s',sprintf('%d pulsos',nnz(fire(t<0.083))),~any(fire(t<0.083)));
        check('Operacao nominal','Pulsos presentes e enable ativo',sprintf('%d pulsos',nnz(fire(ix))),any(fire(ix)) && all(en(ix)));
        tt=t(fire & ix); dt=diff(tt)*1000;
        check('Periodo dos pedidos','16.667 ms +/- 1.01 ms (quantizacao MIL)', ...
            sprintf('media %.3f ms',mean(dt)),~isempty(dt) && all(abs(dt-16.667)<=1.01));
    case '02_desarmada'
        rpmCheck(t>=0.10,3600,'RPM continua valido com ARM=0');
        check('ARM=0','Nenhum pulso, enable=0, PW=0',sprintf('%d pulsos',nnz(fire)),~any(fire|en|d.INJ_width_us~=0));
    case '03_tps_falha_hall'
        ix=t>=0.24 & t<0.30;
        rpmCheck(ix,3600,'RPM durante falha TPS');
        cut(ix,'Corte por TPS fora da faixa');
        check('Recuperacao TPS','Pulsos apos 0.30 s',sprintf('%d pulsos',nnz(fire & t>=0.30 & t<0.43)),any(fire & t>=0.30 & t<0.43));
        last=max(t(r.event));
        cut(t>=0.485,'Timeout Hall - permissao e PW zerados');
        check('Perda Hall','Nenhum novo pulso apos ultima captura',sprintf('ultima captura observada %.3f s',last),~any(fire(t>last)));
        check('Rotacao apos timeout','RPM=0 e diagnostico invalido',sprintf('max %.3f RPM',max(d.RPM(t>=0.485))),all(d.RPM(t>=0.485)==0 & d.RPM_diag(t>=0.485)~=0));
    case '04_tps_varredura'
        for j=1:size(s.patamares,1)
            a=s.patamares(j,:); ix=t>=a(2)-0.075 & t<a(2)-1e-9;
            err=max(abs(d.TPS_pct(ix)-a(3)));
            tol=50/abs(diff(c.ECU_TPS_CFG(1:2)))+0.01;
            check(sprintf('TPS %.0f%% - regime',a(3)),sprintf('Erro <= %.4f pp',tol),sprintf('%.5f pp',err),any(ix) && err<=tol && all(d.TPS_valid(ix)==1));
        end
        rpmCheck(t>=0.10,3600,'RPM durante varredura TPS');
    case '05_tps_degrau'
        ix=t>=0.25; alvo=tpsReal(countsTPS(80,c),c); inicial=tpsReal(countsTPS(10,c),c);
        j=find(ix & d.TPS_pct>=inicial+0.9*(alvo-inicial)-1e-9,1);
        n90=max(1,ceil(log(0.1)/log(max(1-c.ECU_TPS_CFG(5),eps))));
        esperado=(n90-1)*0.001;
        obtido=NaN; if ~isempty(j), obtido=t(j)-0.25; end
        check('Tempo de resposta 90% do TPS','Erro <= 1 ms vs filtro discreto',sprintf('obtido %.3f ms; esperado %.3f ms',1000*obtido,1000*esperado),isfinite(obtido) && abs(obtido-esperado)<=0.00101);
        check('Resposta monotona do TPS','Sem reducao apos degrau positivo',sprintf('min delta %.6g pp',min(diff(d.TPS_pct(ix)))),all(diff(d.TPS_pct(ix))>=-1e-8));
    case '06_rpm_varredura'
        for j=1:size(s.patamares,1)
            a=s.patamares(j,:); ix=t>=a(2)-0.10 & t<a(2)-1e-9;
            rpmCheck(ix,a(3),sprintf('Patamar %.0f RPM',a(3)));
        end
    case '07_interpolacao'
        ix=t>=0.18 & t<=0.75;
        rpmCheck(ix,1750,'RPM fora dos nos');
        tol=max(0.05,50/abs(diff(c.ECU_TPS_CFG(1:2)))+0.01);
        check('TPS fora dos nos',sprintf('42%% +/- %.4f pp',tol),sprintf('media %.4f%%',mean(d.TPS_pct(ix))),all(abs(d.TPS_pct(ix)-42)<=tol));
        check('Interpolacao bilinear em operacao','PW de referencia e pedidos presentes',sprintf('PW medio %.3f us; %d pulsos',mean(d.INJ_width_us(ix)),nnz(fire & ix)),all(en(ix)) && any(fire & ix) && all(abs(d.INJ_width_us(ix)-r.pw(ix))<=1));
    case '08_sobrerrotacao'
        rpmCheck(t>=0.10 & t<=0.20,3600,'RPM antes da sobrerrotacao');
        ix=t>=s.janela(1)+0.002 & t<=s.janela(2)-0.001;
        cut(ix,'Corte por sobrerrotacao');
        check('Rejeicao de periodo curto','RPM invalido durante 6000 RPM',sprintf('max %.2f RPM',max(d.RPM(ix))),all(d.RPM(ix)==0 & d.RPM_diag(ix)~=0));
        rpmCheck(t>=0.55 & t<=0.75,3600,'Nova sincronizacao apos sobrerrotacao');
        check('Recuperacao da injecao','Pulsos apos recuperacao',sprintf('%d pulsos',nnz(fire & t>=0.55)),any(fire & t>=0.55));
    case '09_overflow_tim2'
        wrap=find(diff(double(d.Counter_us))<0);
        check('Overflow realmente exercitado','Uma passagem por 2^32',sprintf('%d wraps',numel(wrap)),numel(wrap)==1);
        rpmCheck(t>=0.09 & t<=0.47,3600,'Continuidade RPM atraves do wrap');
        check('Captura atravessa overflow','CCR cruza zero uma vez apos inicio',sprintf('%d wraps CCR',nnz(diff(double(d.Capture_us))<0)),nnz(diff(double(d.Capture_us))<0)==1);
        check('Injecao apos wrap','Pulsos antes e depois',sprintf('%d / %d',nnz(fire & t<0.10),nnz(fire & t>0.11)),any(fire & t<0.10) && any(fire & t>0.11));
    case '10_overrun'
        ix=t>=0.25 & t<0.28;
        cut(ix,'Corte e ressincronizacao apos overrun');
        check('Diagnostico overrun','Codigo 4 no instante de overrun',sprintf('codigo %.0f',d.RPM_diag(d.Capture_overrun~=0)),all(d.RPM_diag(d.Capture_overrun~=0)==4));
        rpmCheck(t>=0.33 & t<=0.75,3600,'RPM recuperado apos overrun');
        check('Injecao recuperada','Pulsos apos nova sincronizacao',sprintf('%d pulsos',nnz(fire & t>=0.33)),any(fire & t>=0.33));
    case '11_adc_status'
        ix=t>=0.24 & t<0.30;
        cut(ix,'Corte por status ADC invalido');
        check('Flag TPS valida','TPS_valid=0 durante status ADC=1',sprintf('%d amostras invalidas',nnz(~d.TPS_valid(ix))),all(d.TPS_valid(ix)==0));
        rpmCheck(ix,3600,'RPM durante falha de conversao');
        check('Recuperacao ADC','Pulsos apos status normal',sprintf('%d pulsos',nnz(fire & t>=0.30)),any(fire & t>=0.30));
    case '12_sem_hall'
        cut(true(size(t)),'Sem Hall desde o inicio');
        check('RPM sem Hall','RPM=0 em todo o ensaio',sprintf('max %.0f RPM',max(d.RPM)),all(d.RPM==0));
    case {'13_pw_max','14_pw_min'}
        ix=t>=0.10 & t<=0.45;
        rpmCheck(ix,3600,'Sensores RPM validos');
        check('TPS valido','TPS_valid=1 no regime',sprintf('%d invalidas',nnz(~d.TPS_valid(ix))),all(d.TPS_valid(ix)==1));
        cut(ix,'Rejeicao da largura fora do limite');
        raw=0.5*r.map(ix)+s.pwCfg(1);
        if strcmp(s.id,'13_pw_max')
            check('Limite superior exercitado','PW solicitado > max',sprintf('min %.2f > limite %.2f us',min(raw),s.pwCfg(3)),all(raw>s.pwCfg(3)));
        else
            check('Limite inferior exercitado','PW solicitado < min',sprintf('max %.2f < limite %.2f us',max(raw),s.pwCfg(2)),all(raw<s.pwCfg(2)));
        end
end
    function check(criterio,esperado,obtido,ok)
        if isscalar(ok) && ok, st="PASS"; else, st="FAIL"; end
        R=[R;linha(s.id,criterio,esperado,obtido,st)];
    end
    function rpmCheck(ix,rpm,criterio)
        e=max(abs(d.RPM(ix)-rpm));
        check(criterio,sprintf('%.0f RPM +/- 1 RPM; diag=0',rpm), ...
            sprintf('erro max %.6g RPM',e),any(ix) && e<=1 && all(d.RPM_diag(ix)==0));
    end
    function cut(ix,criterio)
        check(criterio,'enable=0, fire=0 e PW=0', ...
            sprintf('%d violacoes',nnz(en(ix)|fire(ix)|d.INJ_width_us(ix)~=0)), ...
            any(ix) && ~any(en(ix)|fire(ix)|d.INJ_width_us(ix)~=0));
    end
end

function R=novoRelatorio()
R=table('Size',[0 5],'VariableTypes',repmat({'string'},1,5), ...
    'VariableNames',{'Cenario','Criterio','Esperado','Obtido','Status'});
end
function R=linha(id,criterio,esperado,obtido,st)
R=table(string(id),string(criterio),string(esperado),string(obtido),string(st), ...
    'VariableNames',{'Cenario','Criterio','Esperado','Obtido','Status'});
end

function plotarCenario(s,d,outdir,mostrar)
f=figure('Name',s.nome,'Color','w','Visible',vis(mostrar),'Position',[80 70 1150 850]);
if ~mostrar, cleanup=onCleanup(@()close(f)); end %#ok<NASGU>
L=tiledlayout(f,6,1,'TileSpacing','compact','Padding','compact');
title(L,s.nome,'Interpreter','none');
t=d.Tempo_s;
a(1)=nexttile(L); plot(t,d.RPM,'LineWidth',1.25); hold on;
if any(isfinite(d.RPM_cmd)), plot(t,d.RPM_cmd,'--','LineWidth',1); legend('Medido','Estimulo nominal','Location','best'); end
ylabel('RPM'); grid on;
a(2)=nexttile(L); plot(t,d.TPS_pct,'LineWidth',1.25); hold on; plot(t,d.TPS_cmd_pct,'--');
legend('Filtrado','Comando sintetico','Location','best'); ylabel('TPS (%)'); grid on;
a(3)=nexttile(L); plot(t,d.INJ_width_us,'LineWidth',1.25); hold on; plot(t,d.PW_ref_us,'--');
legend('Modelo','Referencia','Location','best'); ylabel('PW (us)'); grid on;
a(4)=nexttile(L); stairs(t,d.INJ_fire,'LineWidth',1); hold on; stairs(t,d.INJ_enable,'--');
legend('Pedido de pulso','Permissao','Location','best'); ylim([-0.1 1.15]); ylabel('Injecao'); grid on;
a(5)=nexttile(L); stairs(t,d.TPS_valid,'LineWidth',1); hold on; stairs(t,double(d.ADC_status~=0),'--'); stairs(t,double(d.Capture_overrun~=0),':','LineWidth',1.2);
legend('TPS valido','Erro ADC','Overrun','Location','best'); ylim([-0.1 1.15]); ylabel('Flags'); grid on;
a(6)=nexttile(L); stairs(t,d.RPM_diag,'LineWidth',1); ylim([-0.2 5.2]); yticks(0:5); ylabel('Diag RPM'); xlabel('Tempo (s)'); grid on;
linkaxes(a,'x'); xlim([0 t(end)]);
exportar(f,outdir,s.id);
if strcmp(s.id,'09_overflow_tim2')
    f2=figure('Name','TIM2 - timestamps no overflow','Color','w','Visible',vis(mostrar));
    if ~mostrar, cleanup2=onCleanup(@()close(f2)); end %#ok<NASGU>
    plot(t,double(d.Counter_us),'LineWidth',1.2); hold on; stairs(t,double(d.Capture_us)); grid on;
    xlabel('Tempo (s)'); ylabel('Timestamp (us)'); legend('CNT','CCR1','Location','best');
    title('Transbordamento do contador de 32 bits'); exportar(f2,outdir,'09b_overflow_timestamps');
end
end

function plotarMapa(c,outdir,mostrar)
f=figure('Name','Mapa Alpha-N','Color','w','Visible',vis(mostrar),'Position',[80 80 1150 520]);
if ~mostrar, cleanup=onCleanup(@()close(f)); end %#ok<NASGU>
L=tiledlayout(f,1,2,'TileSpacing','compact');
[r,t]=meshgrid(c.ECU_RPM_BP,c.ECU_TPS_BP);
[rq,tq]=meshgrid(linspace(min(c.ECU_RPM_BP),max(c.ECU_RPM_BP),101),linspace(min(c.ECU_TPS_BP),max(c.ECU_TPS_BP),101));
z=interp2(r,t,c.ECU_MAP_US,rq,tq,'linear');
nexttile(L); surf(rq,tq,z,'EdgeColor','none'); hold on; plot3(r(:),t(:),c.ECU_MAP_US(:),'k.','MarkerSize',12);
xlabel('RPM'); ylabel('TPS (%)'); zlabel('Tempo efetivo (us/ciclo)'); title('Superficie interpolada'); colorbar; grid on; view(135,30);
nexttile(L); contourf(rq,tq,z,16,'LineColor','none'); hold on; plot(r(:),t(:),'k.','MarkerSize',10);
xlabel('RPM'); ylabel('TPS (%)'); title('Mapa e pontos de calibracao'); colorbar;
title(L,'Alpha-N demonstrativo - nao representa calibracao validada com combustivel');
exportar(f,outdir,'15_mapa_alpha_n');
end
function exportar(f,outdir,id)
savefig(f,fullfile(outdir,[id '.fig']));
exportgraphics(f,fullfile(outdir,[id '.png']),'Resolution',200);
end
function s=vis(b)
if b, s='on'; else, s='off'; end
end
