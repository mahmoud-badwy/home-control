/******************************************************************************
 * File: relay.c
 * Module: Relay HAL (Hardware Abstraction Layer)
 * Description: Lamp relay (PA2) and plug relay (PA3) on a 2-channel module
 * Author: Ahmedhh
 * Date: December 2, 2026
 ******************************************************************************/

#include "relay.h"
#include "../inc/tm4c123gh6pm.h"


/* Remembers the logical state of each relay (index = RELAY_LAMP / RELAY_PLUG) */
static uint8_t relayState[2] = {RELAY_OFF, RELAY_OFF};

/*
 * GetPin
 * Maps a relay identifier to its TM4C123 pin.
 */
static uint8_t GetPin(uint8_t relay)
{
    return (relay == RELAY_LAMP) ? RELAY_LAMP_PIN : RELAY_PLUG_PIN;
}

/*
 * Relay_Init
 * Preload the inactive levels before enabling PA2 and PA3.
 */
void Relay_Init(void)
{
    /* Preload inactive output levels before enabling the pins. */
    SYSCTL_RCGCGPIO_R |= 0x01U;
    while (!(SYSCTL_PRGPIO_R & 0x01U)) {}
    GPIO_PORTA_AFSEL_R &= ~0x0CU;
    GPIO_PORTA_AMSEL_R &= ~0x0CU;
    GPIO_PORTA_PCTL_R &= ~0x0000FF00U;
    GPIO_PORTA_ODR_R &= ~0x0CU;
    if (RELAY_ACTIVE_LEVEL == LOW) GPIO_PORTA_DATA_R |= 0x0CU;
    else GPIO_PORTA_DATA_R &= ~0x0CU;
    GPIO_PORTA_DIR_R |= 0x0CU;
    GPIO_PORTA_DEN_R |= 0x0CU;

    Relay_Set(RELAY_LAMP, RELAY_OFF);
    Relay_Set(RELAY_PLUG, RELAY_OFF);
}

/*
 * Relay_Set
 * ON  -> write the active level   (LOW on an active-low module)
 * OFF -> write the inactive level (HIGH on an active-low module)
 */
void Relay_Set(uint8_t relay, uint8_t state)
{
    uint8_t level;

    if (state == RELAY_ON)
    {
        level = RELAY_ACTIVE_LEVEL;
    }
    else
    {
        level = !RELAY_ACTIVE_LEVEL;
    }

    DIO_WritePin(RELAY_PORT, GetPin(relay), level);
    relayState[relay] = state;
}

/*
 * Relay_Get
 * Returns the last state written with Relay_Set.
 */
uint8_t Relay_Get(uint8_t relay)
{
    return relayState[relay];
}
