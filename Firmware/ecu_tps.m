function [tps,valid] = ecu_tps(counts,status,cfg)
%#codegen
persistent filt initialized
if isempty(initialized)
    initialized = false;
    filt = 0.0;
end
x = double(counts(1));
closed = cfg(1); opened = cfg(2);
valid = status == 0 && isfinite(x) && x >= cfg(3) && x <= cfg(4) ...
    && abs(opened-closed) >= 100 && cfg(5)>0 && cfg(5)<=1;
tps = 0.0;
if ~valid
    initialized = false;
    return;
end
v = min(100.0,max(0.0,100.0*(x-closed)/(opened-closed)));
if ~initialized
    filt = v;
    initialized = true;
else
    filt = filt + cfg(5)*(v-filt);
end
tps = filt;
end
