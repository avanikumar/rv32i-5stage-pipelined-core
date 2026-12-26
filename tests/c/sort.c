/* A global array (.bss, cleared by the start-up code), pseudo-random data and a bubble sort. */
static int data[16];

int main(void)
{
    volatile unsigned seed = 2463534242u;
    unsigned x = seed;
    int sum_before = 0, sum_after = 0, fails = 0;

    for (int i = 0; i < 16; i++) {                 /* xorshift32: no multiplier needed */
        x ^= x << 13; x ^= x >> 17; x ^= x << 5;
        data[i] = (int)(x & 0xFFF) - 2048;         /* signed values, both signs present */
        sum_before += data[i];
    }

    for (int i = 0; i < 15; i++)
        for (int j = 0; j < 15 - i; j++)
            if (data[j] > data[j + 1]) { int t = data[j]; data[j] = data[j + 1]; data[j + 1] = t; }

    for (int i = 0; i < 16; i++) sum_after += data[i];
    for (int i = 0; i < 15; i++) if (data[i] > data[i + 1]) fails++;
    if (sum_before != sum_after) fails++;
    return fails;
}