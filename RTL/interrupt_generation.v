
`timescale 1ns / 1ps

module interrupt_generation (
    input  wire PCLK,
    input  wire PRESETn,

    input  wire dma_done,
    input  wire dma_error,

    input  wire irq_enable,
    input  wire irq_clear,

    output reg  DMA_IRQ
);

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            DMA_IRQ <= 1'b0;
        end
        else begin
            // Default: interrupt is a one-cycle pulse
            DMA_IRQ <= 1'b0;

            // Generate a new interrupt for each completion or error
            if (irq_enable && (dma_done || dma_error))
                DMA_IRQ <= 1'b1;
        end
    end

endmodule
