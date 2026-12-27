/******************************************************************************
 * File: systick.h
 * Module: SysTick (System Timer)
 * Description: 1 ms interrupt time base + a "one second passed" flag
 * Author: Ahmedhh
 * Date: December 3, 2026
 ******************************************************************************/

#ifndef SYSTICK_H_
#define SYSTICK_H_

#include <stdint.h>

#define SYSTICK_RELOAD_1MS      16000   /* 16 MHz -> 16000 counts = 1 ms */

/* Starts SysTick with a 1 ms interrupt. Enable global interrupts after initialization. */
void SysTick_Init(void);

/* Milliseconds since SysTick_Init */
uint32_t Millis(void);

/* Returns 1 once every second (the flag is cleared when read) */
uint8_t SysTick_SecondElapsed(void);

/* Interrupt service routine (registered in RAM by main.c) */
void Home_SysTick_Handler(void);

#endif /* SYSTICK_H_ */
