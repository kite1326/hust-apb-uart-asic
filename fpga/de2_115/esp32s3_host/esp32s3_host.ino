// esp32s3_host.ino - ESP32-S3 (DevKitC-1 N16R8 hoặc board tương tự) làm hai việc cho kit DE2-115:
//   1. Cầu USB-UART thay USB-TTL: mọi ký tự gõ trên PC đi vào rx của chip, mọi byte chip phát hiện lên PC.
//   2. SPI master thay RP2040 của board Tiny Tapeout: dòng bắt đầu bằng '!' là lệnh đọc/ghi thanh ghi qua SPI.
//
// Arduino IDE: board "ESP32S3 Dev Module", cắm cáp vào cổng USB ghi "COM" (hoặc "UART") của board,
// để "USB CDC On Boot: Disabled". Nếu cắm vào cổng "USB" (USB gốc của chip) thì chọn "USB CDC On Boot: Enabled".
// Terminal trên PC: 115200 8N1 ở cả hai cách; baud của UART nối với FPGA đổi bằng lệnh !b.
//
// Gõ !h để xem lệnh. Ví dụ: !init (CFG = 8N1), !t Hello (chip phát "Hello"), !r STAT, !w BAUD C0A2.
#include <Arduino.h>
#include <SPI.h>
#include <string.h>
#include <stdlib.h>
#include <ctype.h>

// ---- Chân ESP32-S3. Tránh GPIO19/20 (USB), 26-37 (flash và PSRAM octal của N16R8), 0/3/45/46 (strapping).
static const int PIN_FPGA_TX  = 17;   // -> JP5 chân 1  (GPIO[0], rx của chip)
static const int PIN_FPGA_RX  = 18;   // <- JP5 chân 2  (GPIO[1], tx của chip)
static const int PIN_SPI_CS   = 10;   // -> JP5 chân 13 (GPIO[10])
static const int PIN_SPI_SCK  = 12;   // -> JP5 chân 14 (GPIO[11])
static const int PIN_SPI_MOSI = 11;   // -> JP5 chân 15 (GPIO[12])
static const int PIN_SPI_MISO = 13;   // <- JP5 chân 16 (GPIO[13])

static const uint32_t PC_BAUD   = 115200;
static const uint32_t SPI_HZ    = 1000000;      // spi2apb chịu tối đa 2,5 MHz (clk 25 MHz / 10)
static const uint32_t CHIP_CLK  = 25000000;     // clock của chip trên kit (PLL 50 -> 25 MHz)
static uint32_t       fpgaBaud  = 115200;       // baud reset của chip: BAUD = 0x900D

struct RegName {
  const char *name;
  uint8_t     addr;
};

static const RegName REGS[] = {
  {"TXDATA", 0x00}, {"RXDATA", 0x04}, {"CFG", 0x08}, {"CTRL", 0x0C},
  {"STAT", 0x10},   {"BAUD", 0x14},   {"IER", 0x18},
};

// Một khung SPI 56 bit (7 byte, CS thấp suốt khung):
//   MOSI: B0 lệnh ([7] 1 = ghi, [3:0] = địa chỉ / 4), B1 đệm, B2..B5 dữ liệu ghi, B6 = 0
//   MISO: B2..B5 dữ liệu đọc, B6 [1] cmd_err, [0] pslverr
static uint8_t spiFrame(bool write, uint8_t addr, uint32_t wdata, uint32_t *rdata) {
  uint8_t tx[7] = {
    (uint8_t)((write ? 0x80 : 0x00) | ((addr >> 2) & 0x0F)), 0x00,
    (uint8_t)(wdata >> 24), (uint8_t)(wdata >> 16), (uint8_t)(wdata >> 8), (uint8_t)wdata,
    0x00,
  };
  uint8_t rx[7];

  SPI.beginTransaction(SPISettings(SPI_HZ, MSBFIRST, SPI_MODE0));
  digitalWrite(PIN_SPI_CS, LOW);
  delayMicroseconds(2);
  for (int i = 0; i < 7; i++)
    rx[i] = SPI.transfer(tx[i]);
  delayMicroseconds(2);
  digitalWrite(PIN_SPI_CS, HIGH);
  SPI.endTransaction();
  delayMicroseconds(5);

  if (rdata)
    *rdata = ((uint32_t)rx[2] << 24) | ((uint32_t)rx[3] << 16) | ((uint32_t)rx[4] << 8) | rx[5];
  return rx[6];
}

static void printStatus(uint8_t st) {
  if (st & 0x02)
    Serial.print("  cmd_err");
  else if (st & 0x01)
    Serial.print("  pslverr");
  else
    Serial.print("  ok");
  Serial.println();
}

static const char *regName(uint8_t addr) {
  for (const RegName &r : REGS)
    if (r.addr == addr)
      return r.name;
  return "?";
}

// Nhận tên (STAT) hoặc địa chỉ hex (10, 0x10). Địa chỉ phải chia hết cho 4 và <= 0x3C.
static bool parseAddr(const char *s, uint8_t *addr) {
  if (!s)
    return false;
  for (const RegName &r : REGS) {
    if (strcasecmp(s, r.name) == 0) {
      *addr = r.addr;
      return true;
    }
  }
  char *end;
  unsigned long v = strtoul(s, &end, 16);
  if (*s == '\0' || *end != '\0' || v > 0x3C || (v & 3)) {
    Serial.println("  địa chỉ phải là tên thanh ghi hoặc hex chia hết cho 4, từ 00 tới 3C");
    return false;
  }
  *addr = (uint8_t)v;
  return true;
}

static void regRead(uint8_t addr) {
  uint32_t v;
  uint8_t st = spiFrame(false, addr, 0, &v);
  Serial.printf("  %-6s (0x%02X) = 0x%08lX", regName(addr), addr, (unsigned long)v);
  if (addr == 0x04 && !(st & 0x03) && isprint((int)(v & 0xFF)))
    Serial.printf("  '%c'", (char)(v & 0xFF));
  printStatus(st);
}

static uint8_t regWrite(uint8_t addr, uint32_t v, bool quiet) {
  uint8_t st = spiFrame(true, addr, v, nullptr);
  if (!quiet) {
    Serial.printf("  %-6s (0x%02X) <- 0x%08lX", regName(addr), addr, (unsigned long)v);
    printStatus(st);
  }
  return st;
}

// Phát một byte như firmware trên RP2040: chờ STAT.tx_done, ghi TXDATA, ghi CTRL.start_tx.
static bool chipSend(uint8_t b) {
  uint32_t stat = 0;
  uint32_t t0 = millis();
  do {
    if (spiFrame(false, 0x10, 0, &stat) & 0x03)
      return false;
    if (millis() - t0 > 200)
      return false;          // TX bị CTS giữ, hoặc dây SPI chưa nối
  } while (!(stat & 0x01));
  if (regWrite(0x00, b, true) & 0x03)
    return false;
  return !(regWrite(0x0C, 0x01, true) & 0x03);
}

static void help() {
  Serial.println();
  Serial.println("Gõ chữ bình thường: gửi thẳng vào rx của chip (UART). Dòng bắt đầu bằng '!' là lệnh SPI:");
  Serial.println("  !init              CFG = 0x03 (8N1). Cần sau mỗi lần reset chip, vì CFG reset = 5N1");
  Serial.println("  !r <reg>           đọc thanh ghi: TXDATA RXDATA CFG CTRL STAT BAUD IER, hoặc địa chỉ hex (1C = sai)");
  Serial.println("  !w <reg> <hex>     ghi thanh ghi, ví dụ !w CFG 1B (8E1), !w IER 2, !w CTRL 100 (reset mềm)");
  Serial.println("  !s                 đọc CFG, STAT, BAUD, IER");
  Serial.println("  !t <chuỗi>         chip phát chuỗi qua TXDATA/CTRL, chuỗi quay về PC qua cầu UART");
  Serial.println("  !b <baud>          đổi baud phía ESP32 và in giá trị BAUD tương ứng (chưa ghi vào chip)");
  Serial.println("  !!                 gửi ký tự '!' thật vào chip");
  Serial.printf("UART tới chip đang ở %lu baud, SPI %lu Hz\n", (unsigned long)fpgaBaud, (unsigned long)SPI_HZ);
}

static void runCommand(char *line) {
  char *cmd = strtok(line, " \t");
  if (!cmd)
    return;
  Serial.println();

  if (strcasecmp(cmd, "h") == 0 || strcmp(cmd, "?") == 0) {
    help();
  } else if (strcasecmp(cmd, "init") == 0) {
    regWrite(0x08, 0x03, false);
  } else if (strcasecmp(cmd, "r") == 0) {
    uint8_t addr;
    if (parseAddr(strtok(nullptr, " \t"), &addr))
      regRead(addr);
  } else if (strcasecmp(cmd, "w") == 0) {
    uint8_t addr;
    char *reg = strtok(nullptr, " \t");
    char *val = strtok(nullptr, " \t");
    if (!reg || !val)
      Serial.println("  dùng: !w <reg> <hex>");
    else if (parseAddr(reg, &addr))
      regWrite(addr, strtoul(val, nullptr, 16), false);
  } else if (strcasecmp(cmd, "s") == 0) {
    const uint8_t addrs[] = {0x08, 0x10, 0x14, 0x18};   // không đọc RXDATA ở đây: đọc RXDATA xoá rx_done
    for (uint8_t a : addrs)
      regRead(a);
  } else if (strcasecmp(cmd, "t") == 0) {
    char *text = strtok(nullptr, "");
    if (!text) {
      Serial.println("  dùng: !t <chuỗi>");
      return;
    }
    for (char *p = text; *p; p++) {
      if (!chipSend((uint8_t)*p)) {
        Serial.println("  lỗi: chip không nhận lệnh phát (kiểm tra dây SPI, CFG, CTS)");
        return;
      }
    }
    chipSend('\r');
    chipSend('\n');
  } else if (strcasecmp(cmd, "b") == 0) {
    char *val = strtok(nullptr, " \t");
    uint32_t baud = val ? strtoul(val, nullptr, 10) : 0;
    if (baud < 300 || baud > 1000000) {
      Serial.println("  dùng: !b <baud>, ví dụ !b 9600");
      return;
    }
    // baud = f / (16 * div_int + div_frac)  =>  16 * div_int + div_frac = f / baud (làm tròn)
    uint32_t n = (CHIP_CLK + baud / 2) / baud;
    uint32_t reg = ((n & 0xF) << 12) | (n >> 4);
    fpgaBaud = baud;
    Serial1.updateBaudRate(fpgaBaud);
    Serial.printf("  ESP32 -> chip: %lu baud. Ghi BAUD = %04lX vào chip (!w BAUD %04lX hoặc SW + KEY1)\n",
                  (unsigned long)baud, (unsigned long)reg, (unsigned long)reg);
  } else {
    Serial.println("  lệnh không có, gõ !h");
  }
}

void setup() {
  Serial.begin(PC_BAUD);
  Serial1.begin(fpgaBaud, SERIAL_8N1, PIN_FPGA_RX, PIN_FPGA_TX);
  pinMode(PIN_SPI_CS, OUTPUT);
  digitalWrite(PIN_SPI_CS, HIGH);
  SPI.begin(PIN_SPI_SCK, PIN_SPI_MISO, PIN_SPI_MOSI, -1);   // CS do spiFrame() tự điều khiển
  delay(500);
  Serial.println();
  Serial.println("ESP32-S3 <-> APB4-UART trên DE2-115.");
  help();
}

void loop() {
  static char line[96];
  static int  len         = 0;
  static bool inCmd       = false;
  static bool atLineStart = true;
  static bool swallowLF   = false;

  while (Serial1.available())
    Serial.write((uint8_t)Serial1.read());

  while (Serial.available()) {
    char c = (char)Serial.read();

    if (swallowLF) {                 // CR LF sau một lệnh: bỏ LF, không gửi vào chip
      swallowLF = false;
      if (c == '\n')
        continue;
    }

    if (inCmd) {
      if (c == '\r' || c == '\n') {
        line[len] = '\0';
        inCmd = false;
        atLineStart = true;
        swallowLF = (c == '\r');
        runCommand(line);
        len = 0;
      } else if (c == '!' && len == 0) {
        Serial1.write('!');          // "!!": gửi '!' thật
        inCmd = false;
        atLineStart = false;
      } else if (c == '\b' || c == 0x7F) {
        if (len > 0) {
          len--;
          Serial.print("\b \b");
        }
      } else if (len < (int)sizeof(line) - 1) {
        line[len++] = c;
        Serial.write(c);             // terminal không tự hiện ký tự gõ, nên in lại phần lệnh
      }
    } else if (atLineStart && c == '!') {
      inCmd = true;
      len = 0;
      Serial.write('!');
    } else {
      Serial1.write((uint8_t)c);
      atLineStart = (c == '\r' || c == '\n');
    }
  }
}
