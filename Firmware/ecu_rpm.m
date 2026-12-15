function [rpm,valid,rev,periodRev,diag] = ecu_rpm(cap,overrun,now,cfg)
%#codegen
% TIM2 livre, 1 MHz, ARR=0xFFFFFFFF; captura da mesma borda.
% Leitura do CCR por polling, sem usar resolucao de 1 ms para medir RPM.
persistent seen prev have good n lastPeriod
if isempty(have)
    seen = uint32(0); prev = uint32(0); have = false;
    good = uint8(0); n = 0.0; lastPeriod = 0.0;
end
cap = uint32(cap); now = uint32(now);
rpm = 0.0; valid = false; rev = false; periodRev = 0.0; diag = uint8(1);
ppr = cfg(1);
if ppr < 1 || ppr ~= floor(ppr) || cfg(2)<=0 || cfg(3)<=cfg(2)
    good = uint8(0); have = false; n = 0.0; diag = uint8(5); return;
end
if overrun ~= 0
    seen = cap; have = false; good = uint8(0); n = 0.0;
    diag = uint8(4); return;
end
% Detecta captura nova. Se CNT foi lido antes da captura, adia para o proximo tick.
if cap ~= seen
    age = delta32(now,cap);
    if age < 2147483648.0
        seen = cap;
        if age <= cfg(5)
            if have
                dt = delta32(cap,prev);
                p = dt*ppr;
                if p >= 60000000.0/cfg(3) && p <= 60000000.0/cfg(2) ...
                        && dt <= cfg(4)
                    lastPeriod = p;
                    if good < uint8(2), good = good + uint8(1); end
                    n = n + 1.0;
                    if n >= ppr
                        rev = good >= uint8(2);
                        n = 0.0;
                    end
                else
                    good = uint8(0); n = 0.0;
                    diag = uint8(3);
                end
            end
            prev = cap; have = true;
        else
            have = false; good = uint8(0); n = 0.0;
            diag = uint8(2);
        end
    end
end
if have
    elapsed = delta32(now,prev);
    % Se a captura ocorreu depois da leitura de CNT, nao trate como timeout.
    if elapsed < 2147483648.0
        limit = cfg(4);
        if good >= uint8(2)
            limit = min(limit,max(3000.0,3.0*lastPeriod/ppr));
        end
        if elapsed > limit
            have = false; good = uint8(0); n = 0.0;
            diag = uint8(2);
        end
    end
end
if have && good >= uint8(2) && lastPeriod > 0
    rpm = 60000000.0/lastPeriod;
    periodRev = lastPeriod;
    valid = true; diag = uint8(0);
else
    rev = false;
end
end

function d = delta32(a,b)
% MATLAB uint32 subtrai com saturacao: calcular modulo explicitamente.
d = double(a)-double(b);
if d < 0.0, d = d + 4294967296.0; end
end
