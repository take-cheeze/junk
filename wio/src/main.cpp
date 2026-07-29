#include "rpcWiFi.h"
#include <erpc/erpc_port.h>
 
void setup() {
    Serial.begin(9600);
    while(!Serial); // Wait to open Serial Monitor
    delay(100);
    /*
    pinMode(RTL8720D_CHIP_PU, OUTPUT);
    digitalWrite(RTL8720D_CHIP_PU, LOW);
delay(500);
digitalWrite(RTL8720D_CHIP_PU, HIGH);
delay(500);
*/

    // Serial.println(version);
    // erpc_free(version);
}
 
void loop() {
    Serial.printf("RTL8720 Firmware Version: %s\n", rpc_system_version());
    delay(100);
}
