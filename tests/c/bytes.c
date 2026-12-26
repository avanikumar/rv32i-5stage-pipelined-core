/* Byte and halfword accesses: signed and unsigned loads, partial stores. */
int main(void)
{
    volatile int zero = 0;
    unsigned char buf[16];
    signed char sc[2];
    short hs[2];
    int fails = 0, sum = 0;

    for (int i = 0; i < 16; i++) buf[i] = (unsigned char)((i << 4) + i + zero);   /* 00 11 22 ... FF */
    for (int i = 0; i < 8; i++) { unsigned char t = buf[i]; buf[i] = buf[15 - i]; buf[15 - i] = t; }
    if (buf[0] != 0xFF) fails++;
    if (buf[15] != 0x00) fails++;
    if (buf[7] != 0x88) fails++;
    for (int i = 0; i < 16; i++) sum += buf[i];
    if (sum != 2040) fails++;

    sc[0] = (signed char)(0x80 + zero);
    sc[1] = (signed char)(0x7F + zero);
    if ((int)sc[0] != -128) fails++;
    if ((int)sc[1] != 127) fails++;
    if ((unsigned)(unsigned char)sc[0] != 0x80u) fails++;

    hs[0] = (short)(0x8001 + zero);
    hs[1] = (short)(0x1234 + zero);
    if ((int)hs[0] != -32767) fails++;
    if ((unsigned)(unsigned short)hs[0] != 0x8001u) fails++;
    if ((int)hs[1] != 0x1234) fails++;
    return fails;
}