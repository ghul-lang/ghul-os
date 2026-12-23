/* One position-independent image, whose sections objcopy turns into a PE file. */
ENTRY(start)
SECTIONS
{
    image_base = .;
    . = 0x1000;
    .text : { code_start = .; *(.text .text.*) . = ALIGN(4096); code_end = .; }
    . = ALIGN(4096);
    .data : {
        *(.rodata .rodata.*)
        *(.data.rel.ro .data.rel.ro.*)
        *(.data .data.*)
        *(.got .got.*)
        *(.bss .bss.* COMMON)
        . = ALIGN(16);
        BYTE(0)
    }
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
    /DISCARD/ : { *(.eh_frame .eh_frame_hdr .gcc_except_table .gcc_except_table.* .note.* .comment) }
}
