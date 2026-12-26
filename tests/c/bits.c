/* Shifts, logic and a few classic bit-twiddling routines. */
static int popcount(unsigned v)
{
    int c = 0;
    while (v) { c += (int)(v & 1u); v >>= 1; }
    return c;
}

static unsigned bitrev(unsigned v)
{
    unsigned r = 0;
    for (int i = 0; i < 32; i++) { r = (r << 1) | (v & 1u); v >>= 1; }
    return r;
}

static unsigned gcd(unsigned a, unsigned b)
{
    while (a != b) { if (a > b) a -= b; else b -= a; }
    return a;
}

int main(void)
{
    volatile unsigned a = 0xF0F0F0F0u, one = 1u, g1 = 84u, g2 = 36u;
    volatile int neg = -64;
    int fails = 0;
    if (popcount(a) != 16) fails++;
    if (bitrev(one) != 0x80000000u) fails++;
    if (bitrev(0x0000FFFFu + (one - 1)) != 0xFFFF0000u) fails++;
    if (gcd(g1, g2) != 12u) fails++;
    if ((neg >> 3) != -8) fails++;                       /* arithmetic shift */
    if (((unsigned)neg >> 28) != 0xFu) fails++;          /* logical shift */
    if ((a ^ (a >> 4)) != 0xFFFFFFFFu) fails++;
    return fails;
}