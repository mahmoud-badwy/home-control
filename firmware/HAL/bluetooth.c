/******************************************************************************
 * File: bluetooth.c
 * Module: Bluetooth HAL (HC-05 on UART1)
 * Description: Sends and receives newline-terminated text lines.
 *              The bytes are already waiting in the UART1 ring buffer
 *              (filled by Home_UART1_Handler); here we only assemble lines.
 * Author: Ahmedhh
 * Date: December 3, 2026
 ******************************************************************************/

#include "bluetooth.h"
#include "../MCAL/uart1.h"


static char lineBuffer[BT_LINE_MAX];  /* characters of the line being built */
static uint8_t lineLength = 0;
static uint8_t dropping = 0;          /* 1 = line too long, skip until '\n'  */

void BT_Init(void)
{
    UART1_Init();
    lineLength = 0;
    dropping = 0;
}

void BT_SendLine(const char *text)
{
    UART1_SendString(text);
    UART1_SendChar('\n');
}

/*
 * BT_ReadLine
 * Never waits. Takes what is in the ring buffer:
 *   '\r'        -> ignored (many phone apps send "\r\n")
 *   '\n'        -> line complete: copy it to out, return 1
 *   too long or damaged -> drop the whole line
 */
uint8_t BT_ReadLine(char *out)
{
    char c;
    uint8_t i;

    while (1)
    {
        if (UART1_TakeRxFault())
        {
            dropping = 1;
            lineLength = 0;
        }
        if (!UART1_IsDataAvailable()) break;
        c = UART1_ReadChar();

        if (c == '\r')
        {
            continue;
        }

        if (c == '\n')
        {
            if (dropping)
            {
                dropping = 0;
                lineLength = 0;
                continue;
            }
            for (i = 0; i < lineLength; i++)
            {
                out[i] = lineBuffer[i];
            }
            out[lineLength] = '\0';
            lineLength = 0;
            return 1;
        }

        if (dropping)
        {
            continue;
        }

        if ((unsigned char)c < 32U || (unsigned char)c > 126U)
        {
            dropping = 1;
            continue;
        }

        if (lineLength < (BT_LINE_MAX - 1))
        {
            lineBuffer[lineLength] = c;
            lineLength++;
        }
        else
        {
            dropping = 1;
        }
    }

    return 0;
}
