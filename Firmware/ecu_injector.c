/* GX160 prototype: PA8 = TIM1_CH1 (AF6), active-high. TIM1 exclusively owned.
 * A PWM mode 2 one-pulse starts after 1 us; at update CNT=0 and output low.
 * Independent hardware pulse end even if the Simulink step stalls.
 * Bench only, no fuel. External pull-down and independent fuel cut required.
 */
#include "ecu_injector.h"
#include "stm32g4xx.h"

static uint8_t initialized = 0U;
static uint8_t fault = 0U;

static void stop_pulse(void)
{
    TIM1->CR1 &= ~TIM_CR1_CEN;
    TIM1->CNT = 0U;
    TIM1->EGR = TIM_EGR_UG;
    TIM1->SR = 0U;
}

static void init_timer(void)
{
    RCC->AHB2ENR |= RCC_AHB2ENR_GPIOAEN;
    (void)RCC->AHB2ENR;
    /* Drive pin low before changing to timer alternate function. */
    GPIOA->BSRR = (1UL << (8U+16U));
    GPIOA->OTYPER &= ~(1UL << 8U);
    GPIOA->PUPDR = (GPIOA->PUPDR & ~(3UL << 16U)) | (2UL << 16U);
    GPIOA->MODER = (GPIOA->MODER & ~(3UL << 16U)) | (1UL << 16U);
    /* Clock contract: HCLK 16 MHz, APB2 divider 1. Do not run otherwise. */
    if (SystemCoreClock != 16000000UL || (RCC->CFGR & RCC_CFGR_PPRE2) != 0U) {
        fault = 1U; return;
    }
    RCC->APB2ENR |= RCC_APB2ENR_TIM1EN;
    (void)RCC->APB2ENR;
    RCC->APB2RSTR |= RCC_APB2RSTR_TIM1RST;
    RCC->APB2RSTR &= ~RCC_APB2RSTR_TIM1RST;
    TIM1->CR1 = TIM_CR1_OPM;  /* up, edge aligned, stop at update */
    TIM1->CR2 = 0U;          /* OIS1 = low */
    TIM1->SMCR = 0U;
    TIM1->DIER = 0U;
    TIM1->PSC = 15U;
    TIM1->RCR = 0U;
    TIM1->ARR = 1U;
    TIM1->CCR1 = 1U;
    TIM1->CCMR1 = (7UL << 4U); /* OC1M=0111 PWM mode 2, no preload */
    TIM1->CCER = TIM_CCER_CC1E; /* CH1 only, active high */
    TIM1->EGR = TIM_EGR_UG;
    TIM1->SR = 0U;
    TIM1->BDTR = TIM_BDTR_OSSI | TIM_BDTR_OSSR | TIM_BDTR_MOE;
    GPIOA->AFR[1] = (GPIOA->AFR[1] & ~15UL) | 6UL;
    GPIOA->OSPEEDR &= ~(3UL << 16U);
    GPIOA->MODER = (GPIOA->MODER & ~(3UL << 16U)) | (2UL << 16U);
}

uint8_t ecu_injector_step(uint8_t enable, uint8_t fire, uint32_t width_us)
{
    if (initialized == 0U) { init_timer(); initialized = 1U; }
    if (fault != 0U) { return 4U; }
    if (enable == 0U || width_us == 0U || width_us > 5000U) {
        stop_pulse(); return 0U;
    }
    if (fire == 0U) { return (TIM1->CR1 & TIM_CR1_CEN) ? 1U : 0U; }
    if ((TIM1->CR1 & TIM_CR1_CEN) != 0U) { return 3U; } /* never retrigger */
    TIM1->CNT = 0U;
    TIM1->ARR = width_us; /* 1 us low, then width_us ticks high */
    TIM1->CCR1 = 1U;
    TIM1->EGR = TIM_EGR_UG;
    TIM1->SR = 0U;
    TIM1->CR1 |= TIM_CR1_CEN;
    return 2U;
}
