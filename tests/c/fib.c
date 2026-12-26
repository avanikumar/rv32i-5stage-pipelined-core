/* Loops, recursion and the call stack. volatile inputs stop the compiler from
   computing the answers at compile time. */
static int fib_iter(int n)
{
    int a = 0, b = 1;
    for (int i = 0; i < n; i++) { int t = a + b; a = b; b = t; }
    return a;
}

static int fib_rec(int n)
{
    return n < 2 ? n : fib_rec(n - 1) + fib_rec(n - 2);
}

int main(void)
{
    volatile int n10 = 10, n12 = 12, n20 = 20;
    int fails = 0;
    if (fib_iter(n10) != 55)   fails++;
    if (fib_iter(n20) != 6765) fails++;
    if (fib_rec(n10) != 55)    fails++;
    if (fib_rec(n12) != 144)   fails++;
    return fails;
}