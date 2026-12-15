function c = ecu_calibracao()
% GX160: valores EXCLUSIVAMENTE demonstrativos para ensaio eletrico seco.
% Nao representam uma calibracao de combustivel do motor.
% TPS: counts ADC2 de 12 bits, medidos DEPOIS do divisor 15k/22k.
c.ECU_TPS_CFG = [369 3320 150 3550 0.15]; % fechado, aberto, min, max, alpha
% RPM: pulsos/rev, rpm min, rpm max, timeout max (us), idade max da captura (us)
% 1 pulso por revolucao e hipotese a confirmar no conjunto magnetico.
c.ECU_RPM_CFG = [1 120 3900 500000 3000];
% Eixos: linhas = TPS (%); colunas = RPM. Valor = tempo efetivo total/ciclo (us)
c.ECU_TPS_BP = [0 10 25 50 75 100];
c.ECU_RPM_BP = [120 300 1000 2000 3000 3600 3900];
c.ECU_MAP_US = [ ...
  900 850 600 500 500 500 500; ...
 1200 1100 800 700 700 700 700; ...
 1600 1500 1200 1100 1100 1100 1100; ...
 2200 2100 1800 1800 1800 1800 1800; ...
 2800 2700 2400 2500 2600 2600 2600; ...
 3400 3300 3000 3200 3400 3500 3500];
% dead time demonstrativo, largura min, max, fracao max da revolucao
c.ECU_PW_CFG = [800 500 5000 0.35];
c.ECU_ARM = false; % OBRIGATORIO: manter false ate ensaio SEM combustivel
end
