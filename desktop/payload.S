.section .rodata.payload,"a",@progbits
.global payload_start
.global payload_end
payload_start:
.incbin "index.html"
payload_end:
