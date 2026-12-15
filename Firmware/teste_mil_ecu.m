function teste_mil_ecu()
% Runs the generated MIL model with synthetic ADC and capture data.
% ECU_ARM override applies only to this simulation, not the hardware model.
root=fileparts(mfilename('fullpath')); addpath(root);
mdl='GX160_ECU_MIL'; load_system(fullfile(root,[mdl '.slx']));
t=(0:0.001:1)'; N=numel(t);
now=uint32(round(t*1e6)); cap=zeros(N,1,'uint32');
edges=50000:16667:450000; last=uint32(0); j=1;
for k=1:N
    while j<=numel(edges) && double(now(k))>=edges(j)
        last=uint32(edges(j)); j=j+1;
    end
    cap(k)=last;
end
adc=repmat(uint16(round((369+3320)/2)),N,1);
% TPS fault during rotation, then recover; Hall stops after 450 ms.
adc(t>=0.24 & t<0.30)=uint16(4095);
vals={adc,zeros(N,1,'uint16'),cap,zeros(N,1,'uint8'),now};
names={'ADC_counts','ADC_status','Capture_us','Capture_overrun','Counter_us'};
ds=Simulink.SimulationData.Dataset;
for k=1:numel(vals)
    ts=timeseries(vals{k},t); ts=setinterpmethod(ts,'zoh');
    ds=ds.addElement(ts,names{k});
end
si=Simulink.SimulationInput(mdl);
si=si.setExternalInput(ds);
si=si.setModelParameter('StopTime','1','SaveOutput','on','OutputSaveName','yout', ...
    'SaveFormat','Dataset','SimulationMode','normal');
si=si.setVariable('ECU_ARM',false,'Workspace',mdl);
a=sim(si); y=a.yout.getElement(2).Values; assert(~any(y.Data(:)));
si=si.setVariable('ECU_ARM',true,'Workspace',mdl);
b=sim(si); y=b.yout.getElement(2).Values;
fire=logical(y.Data(:)); tm=y.Time(:);
assert(any(fire));
assert(~any(fire(tm<0.08 | (tm>=0.24 & tm<0.30) | tm>=0.46)));
r=b.yout.getElement(4).Values;
assert(all(r.Data(r.Time>=0.52)==0));
p=b.yout.getElement(3).Values;
assert(all(double(p.Data(:))<=5000));
figure('Name','GX160 ECU MIL');
subplot(3,1,1); plot(r.Time,r.Data); ylabel('RPM'); grid on;
q=b.yout.getElement(5).Values;
subplot(3,1,2); plot(q.Time,q.Data); ylabel('TPS (%)'); grid on;
subplot(3,1,3); stairs(tm,fire); ylabel('Pedido de pulso'); xlabel('Tempo (s)'); grid on;
fprintf('PASS MIL: ARM, eventos, TPS invalido, perda RPM e limite PW.\n');
end
