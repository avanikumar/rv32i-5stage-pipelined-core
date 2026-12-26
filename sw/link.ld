/* The core has separate instruction and data memories (4 KB each).
   Code runs from IMEM at 0. Data memory only decodes the low 12 address bits, so DMEM is
   placed at 0x2000: that keeps data addresses distinct from code addresses in the program. */
ENTRY(_start)

MEMORY
{
    IMEM (rx) : ORIGIN = 0x00000000, LENGTH = 4K
    DMEM (rw) : ORIGIN = 0x00002000, LENGTH = 4K
}

SECTIONS
{
    .text : { *(.text.start) *(.text .text.*) } > IMEM

    .bss (NOLOAD) : {
        __bss_start = .;
        *(.bss .bss.* COMMON)
        __bss_end = .;
    } > DMEM

    /* Initialized data and constants would live in instruction memory, which loads cannot
       reach. Refuse to link them instead of silently reading wrong values. */
    .unsupported : { *(.data .data.* .sdata .sdata.* .rodata .rodata.* .srodata .srodata.*) } > IMEM
    ASSERT(SIZEOF(.unsupported) == 0, "initialized data or constants are not supported: data memory is separate from code")

    /DISCARD/ : { *(.comment) *(.riscv.attributes) *(.eh_frame*) }
}

_stack_top = ORIGIN(DMEM) + LENGTH(DMEM);