#include <assert.h>
#include <stdio.h>
#include <string.h>
#include "app.h"
#include "protocol.h"
#include "relay.h"
#include "door.h"
static char messages[2048];
static unsigned char relay[2];
void BT_SendLine(const char *s){strcat(messages,s);strcat(messages,"\n");}
void Relay_Set(uint8_t r,uint8_t s){relay[r]=s;}
uint8_t Relay_Get(uint8_t r){return relay[r];}
static void expect(const char*s){assert(strcmp(messages,s)==0);messages[0]=0;}
int main(void){
 App_Init(DOOR_CLOSED); App_OnTemperature(275); expect("TEMP:27.5\n");
 App_HandleLine("LAMP:1"); expect("ACK:LAMP:1\n"); assert(relay[0]==1);
 App_HandleLine("PLUG:1"); expect("ACK:PLUG:1\n"); assert(relay[1]==1);
 App_HandleLine("LAMP:0"); expect("ACK:LAMP:0\n"); assert(relay[0]==0);
 App_HandleLine("PLUG:0"); expect("ACK:PLUG:0\n"); assert(relay[1]==0);
 App_OnDoorChange(DOOR_OPEN); expect("DOOR:OPEN\n");
 App_OnDoorChange(DOOR_CLOSED); expect("DOOR:CLOSED\n");
 App_HandleLine("LIMIT:20"); expect("ACK:LIMIT:20\nALARM:1\n");
 App_HandleLine("STATUS?"); expect("LAMP:0\nPLUG:0\nDOOR:CLOSED\nTEMP:27.5\nALARM:1\n");
 App_OnTemperature(200); expect("TEMP:20.0\nALARM:0\n");
 App_OnTemperature(199); expect("TEMP:19.9\n");
 App_HandleLine("LAMP:2"); expect("ERR:LAMP:2\n"); assert(relay[0]==0);
 App_HandleLine("LIMIT:3a"); expect("ERR:LIMIT:3a\n");
 App_HandleLine("LIMIT:-5"); expect("ACK:LIMIT:-5\nALARM:1\n");
 App_HandleLine("LIMIT:40"); expect("ACK:LIMIT:40\nALARM:0\n");
 puts("PASS: 15 protocol/application scenarios");
}
