/******************************************************************************
 * File: door.c
 * Module: Door HAL (Magnetic reed switch)
 * Description: Edge interrupt on PA4 + 50 ms debounce in the main loop.
 * Author: Ahmedhh
 * Date: December 3, 2026
 ******************************************************************************/

#include "door.h"
#include <intrinsics.h>
#include "../inc/tm4c123gh6pm.h"
#include "../MCAL/systick.h"


#define PA4_BIT     (1 << 4)

static volatile uint8_t edgeSeen = 0;       /* set by the ISR             */
static volatile uint32_t lastEdgeMs = 0;    /* time of the latest edge    */
static uint8_t stableState;                 /* confirmed level of PA4     */

/*
 * Door_Init
 * 1. PA4 = input with internal pull-up (the other reed wire is on GND).
 * 2. Interrupt on BOTH edges: opening and closing both matter.
 */
void Door_Init(void)
{
    SYSCTL_RCGCGPIO_R |= 0x01U;
    while (!(SYSCTL_PRGPIO_R & 0x01U)) {}
    GPIO_PORTA_AFSEL_R &= ~PA4_BIT;
    GPIO_PORTA_AMSEL_R &= ~PA4_BIT;
    GPIO_PORTA_PCTL_R &= ~0x000F0000U;
    GPIO_PORTA_DIR_R &= ~PA4_BIT;
    GPIO_PORTA_PDR_R &= ~PA4_BIT;
    GPIO_PORTA_PUR_R |= PA4_BIT;
    GPIO_PORTA_DEN_R |= PA4_BIT;

    GPIO_PORTA_IM_R &= ~PA4_BIT;
    GPIO_PORTA_IS_R &= ~PA4_BIT;    /* edge-sensitive (not level)      */
    GPIO_PORTA_IBE_R |= PA4_BIT;    /* both edges                      */
    GPIO_PORTA_ICR_R = PA4_BIT;     /* clear any old flag              */
    GPIO_PORTA_IM_R |= PA4_BIT;     /* unmask: PA4 may interrupt       */
    NVIC_EN0_R = (1 << 0);         /* GPIO Port A is interrupt 0      */

    stableState = DIO_ReadPin(DOOR_PORT, DOOR_PIN);
}

/*
 * Home_GPIOA_Handler
 * Runs on every edge of PA4, including each contact bounce.
 * It only records WHEN the last edge happened.
 */
void Home_GPIOA_Handler(void)
{
    GPIO_PORTA_ICR_R = PA4_BIT;     /* acknowledge */
    lastEdgeMs = Millis();
    edgeSeen = 1;
}

/*
 * Door_Update
 * After an edge, wait until the pin has been quiet for 50 ms,
 * then read it once. Bounces just push lastEdgeMs forward.
 */
uint8_t Door_Update(uint32_t nowMs)
{
    uint8_t raw;
    uint8_t changed = 0;
    __istate_t state = __get_interrupt_state();
    (void)nowMs;
    __disable_interrupt();
    if (edgeSeen && ((Millis() - lastEdgeMs) >= DOOR_DEBOUNCE_MS))
    {
        edgeSeen = 0;
        raw = DIO_ReadPin(DOOR_PORT, DOOR_PIN);
        if (raw != stableState)
        {
            stableState = raw;
            changed = 1;
        }
    }
    __set_interrupt_state(state);
    return changed;
}

/*
 * Door_GetState
 */
uint8_t Door_GetState(void)
{
    return (stableState == 1) ? DOOR_OPEN : DOOR_CLOSED;
}
