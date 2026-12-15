function status = ecu_pa8(enable,fire,pw)
%#codegen
% The generated STM32 code uses the dedicated one-pulse C driver.
% In normal host simulation this reports requests, not physical pin timing.
status = uint8(0);
if coder.target('Rtw')
    coder.cinclude('ecu_injector.h');
    status = coder.ceval('ecu_injector_step',uint8(enable),uint8(fire),uint32(pw));
else
    if enable && fire && pw>0, status=uint8(2); end
end
end
