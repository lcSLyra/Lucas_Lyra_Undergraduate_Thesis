#ifndef ECU_INJECTOR_H
#define ECU_INJECTOR_H
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
/* Return: 0 idle/inhibited; 1 active; 2 accepted; 3 busy; 4 config fault. */
uint8_t ecu_injector_step(uint8_t enable, uint8_t fire, uint32_t width_us);
#ifdef __cplusplus
}
#endif
#endif
