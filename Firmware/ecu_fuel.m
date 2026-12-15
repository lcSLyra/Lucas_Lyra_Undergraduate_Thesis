function [enable,fire,pw] = ecu_fuel(mapUs,tpsOk,rpmOk,rev,periodRev,arm,cfg)
%#codegen
% 4 tempos, injecao nao sequencial, 1 pulso por revolucao.
% Mapa efetivo/ciclo dividido em 2; dead time somado POR pulso.
enable = false; fire = false; pw = uint32(0);
if ~arm || ~tpsOk || ~rpmOk || ~isfinite(mapUs) || mapUs<=0 || periodRev<=0
    return;
end
if cfg(1)<0 || cfg(2)<=0 || cfg(3)<cfg(2) || cfg(4)<=0 || cfg(4)>0.5
    return;
end
lim = min(5000.0,min(cfg(3),cfg(4)*periodRev));
w = 0.5*mapUs+cfg(1);
if ~isfinite(w) || w<cfg(2) || w>lim
    return; % nao injetar fora da faixa validada, em vez de saturar silenciosamente
end
enable = true;
pw = uint32(round(w));
fire = rev;
end
