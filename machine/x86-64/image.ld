/* One position-independent image, whose sections objcopy turns into a PE file. */
ENTRY(start)
SECTIONS
{
    image_base = .;
    . = 0x1000;
    /* ghul-llvm puts what must not allocate in a section of its own. */
    .text : { code_start = .; *(.text .text.* ghul_no_allocate) . = ALIGN(4096); code_end = .; }
    . = ALIGN(4096);
    .data : {
        *(.programs)
        . = ALIGN(4096);
        programs_end = .;
        *(.rodata .rodata.*)
        *(.gcc_except_table .gcc_except_table.*)
        *(.data.rel.ro .data.rel.ro.*)
        *(.data .data.*)
        *(.got .got.*)
        *(.bss .bss.* COMMON)
        . = ALIGN(16);
        BYTE(0)
    }

    /* This only gives the variables their places. interrupts.s has the memory, which starts as zeros. */
    .tdata : { *(.tdata .tdata.*) }
    .tbss : { *(.tbss .tbss.*) }
    ASSERT(SIZEOF(.tdata) == 0 && SIZEOF(.tbss) <= 64, "the kernel's thread needs more storage")
    . = ALIGN(4096);
    .eh_frame : { KEEP(*(.eh_frame)) }
    .eh_frame_hdr : { call_table = .; *(.eh_frame_hdr) }
    . = ALIGN(4096);
    .rela : {
        relocations = .;
        *(.rela .rela.*)
        relocations_end = .;
        . = ALIGN(16);
    }
    . = ALIGN(4096);
    .reloc : { KEEP(*(.reloc)) }
    .dynamic : { *(.dynamic) }
    .hash : { *(.hash .gnu.hash) }
    .dynsym : { *(.dynsym) }
    .dynstr : { *(.dynstr) }
    /DISCARD/ : { *(.note.* .comment) }
}
