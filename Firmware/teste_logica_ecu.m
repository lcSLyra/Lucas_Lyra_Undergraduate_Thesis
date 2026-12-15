function teste_logica_ecu()
% Teste das mesmas funcoes usadas pelos MATLAB Function blocks.
% Nao exige hardware nem grava nada. Nao substitui teste MIL e eletrico.
c=ecu_calibracao();
clear ecu_tps ecu_rpm
[t,ok]=ecu_tps(uint16(369),uint16(0),c.ECU_TPS_CFG);
assert(ok && t==0);
clear ecu_tps
[t,ok]=ecu_tps(uint16(3320),uint16(0),c.ECU_TPS_CFG);
assert(ok && t==100);
[~,ok]=ecu_tps(uint16(4095),uint16(0),c.ECU_TPS_CFG); assert(~ok);
[~,ok]=ecu_tps(uint16(1500),uint16(1),c.ECU_TPS_CFG); assert(~ok);
% 3600 RPM: 16667 us between consecutive falling edges; 3 to lock.
for cap=uint32([1000 17667 34334])
    [r,ok,rev,p,~]=ecu_rpm(cap,uint8(0),cap+uint32(200),c.ECU_RPM_CFG);
end
assert(ok && rev && abs(r-3600)<1);
[~,ok,rev,~,~]=ecu_rpm(uint32(34334),uint8(0),uint32(35000),c.ECU_RPM_CFG);
assert(ok && ~rev);
map=interp2(c.ECU_RPM_BP,c.ECU_TPS_BP,c.ECU_MAP_US,3600,50);
assert(map==1800);
[en,f,pw]=ecu_fuel(map,true,true,true,p,false,c.ECU_PW_CFG);
assert(~en && ~f && pw==0);
[en,f,pw]=ecu_fuel(map,true,true,true,p,true,c.ECU_PW_CFG);
assert(en && f && pw==1700);
[en,f,pw]=ecu_fuel(map,false,true,true,p,true,c.ECU_PW_CFG);
assert(~en && ~f && pw==0);
[~,ok,rev,~,~]=ecu_rpm(uint32(34334),uint8(0),uint32(90000),c.ECU_RPM_CFG);
assert(~ok && ~rev);
clear ecu_rpm
for cap=uint32([1000 17667 34334 44334])
    [~,ok,rev,~,~]=ecu_rpm(cap,uint8(0),cap+uint32(100),c.ECU_RPM_CFG);
end
assert(~ok && ~rev); % overspeed
clear ecu_rpm
for cap=uint32([4294950000 4294966667 16038])
    now=uint32(mod(double(cap)+100,4294967296));
    [r,ok,rev,~,~]=ecu_rpm(cap,uint8(0),now,c.ECU_RPM_CFG);
end
assert(ok && rev && abs(r-3600)<1); % wrap
[~,ok,rev,~,d]=ecu_rpm(uint32(16038),uint8(1),uint32(16500),c.ECU_RPM_CFG);
assert(~ok && ~rev && d==4);
clear ecu_tps ecu_rpm
fprintf('PASS: TPS, RPM, timeout, overrun, overspeed, wrap, Alpha-N e permissao.\n');
end
