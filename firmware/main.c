/* Home Appliances Control -- application entry point.
 * Refactored from the board-tested single-file firmware.
 * Course driver and protocol design: Ahmedhh.
 * Keep the existing IAR project, register header and startup/linker settings.
 */
#include <stdint.h>
#include <intrinsics.h>
#include "MCAL/systick.h"
#include "MCAL/uart1.h"
#include "HAL/relay.h"
#include "HAL/door.h"
#include "HAL/lm35.h"
#include "HAL/bluetooth.h"
#include "APP/app.h"

/* Single translation unit (unity build): IAR compiles only main.c.
 * Keep the module files on disk; do not add them as separate build inputs.
 */
#include "MCAL/dio.c"
#include "MCAL/adc.c"
#include "MCAL/systick.c"
#include "MCAL/uart1.c"
#include "HAL/relay.c"
#include "HAL/door.c"
#include "HAL/lm35.c"
#include "HAL/bluetooth.c"
#include "APP/protocol.c"
#include "APP/app.c"

/* ===== Runtime vector registration: no custom linker or startup required ===== */
#define HOME_VTOR (*(volatile uint32_t *)0xE000ED08UL)
#define HOME_VECTOR_COUNT 155U
#if defined(__ICCARM__)
#pragma data_alignment=1024
static uint32_t homeVectors[HOME_VECTOR_COUNT];
#else
static uint32_t homeVectors[HOME_VECTOR_COUNT] __attribute__((aligned(1024)));
#endif

static void Home_InstallVectors(void)
{
    uint32_t i;
    const volatile uint32_t *oldVectors =
        (const volatile uint32_t *)(uintptr_t)HOME_VTOR;
    /* Preserve existing exception and IRQ entries. Only replace our three. */
    for (i = 0; i < HOME_VECTOR_COUNT; ++i)
        homeVectors[i] = oldVectors[i];
    homeVectors[15] = ((uint32_t)(uintptr_t)&Home_SysTick_Handler) | 1U;
    homeVectors[16] = ((uint32_t)(uintptr_t)&Home_GPIOA_Handler) | 1U;
    homeVectors[22] = ((uint32_t)(uintptr_t)&Home_UART1_Handler) | 1U;
    __DSB();
    HOME_VTOR = (uint32_t)(uintptr_t)homeVectors;
    __DSB();
    __ISB();
}

volatile uint32_t uptimeMs = 0;
volatile int16_t temperatureTenths = 0;
volatile uint8_t doorState = 0;
volatile uint8_t alarmState = 0;
volatile int16_t temperatureLimit = APP_DEFAULT_LIMIT;

int main(void)
{
    char line[BT_LINE_MAX];
    uint32_t lastSample;

    __disable_interrupt();
    Relay_Init();
    Home_InstallVectors();
    SysTick_Init();
    Door_Init();
    LM35_Init();
    BT_Init();
    __enable_interrupt();

    doorState = Door_GetState();
    App_Init(doorState);
    App_OnDoorChange(doorState);
    temperatureTenths = LM35_ReadTenths();
    App_OnTemperature(temperatureTenths);
    lastSample = Millis();

    while (1)
    {
        if (BT_ReadLine(line))
            App_HandleLine(line);
        if (Door_Update(Millis()))
        {
            doorState = Door_GetState();
            App_OnDoorChange(doorState);
        }
        uptimeMs = Millis();
        if ((uint32_t)(uptimeMs - lastSample) >= 1000U)
        {
            lastSample = uptimeMs;
            temperatureTenths = LM35_ReadTenths();
            App_OnTemperature(temperatureTenths);
        }
        alarmState = App_GetAlarm();
        temperatureLimit = App_GetLimit();
        /* No blocking delays. IRQs collect incoming data and door edges. */
    }
}
