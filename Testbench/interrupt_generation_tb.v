`timescale 1ns/1ps

module interrupt_generation_tb;

    reg PCLK;
    reg PRESETn;

    reg dma_done;
    reg dma_error;

    reg irq_enable;
    reg irq_clear;

    wire DMA_IRQ;


    // DUT
    interrupt_generation DUT (

        .PCLK(PCLK),
        .PRESETn(PRESETn),

        .dma_done(dma_done),
        .dma_error(dma_error),

        .irq_enable(irq_enable),
        .irq_clear(irq_clear),

        .DMA_IRQ(DMA_IRQ)
    );


    // Clock generation
    initial begin
        PCLK = 1'b0;

        forever #5 PCLK = ~PCLK;
    end


    // Test sequence
    initial begin

        // Initial conditions
        PRESETn   = 1'b0;

        dma_done  = 1'b0;
        dma_error = 1'b0;

        irq_enable = 1'b0;
        irq_clear  = 1'b0;


        // --------------------------------
        // RESET
        // --------------------------------

        #20;
        PRESETn = 1'b1;


        // --------------------------------
        // ENABLE INTERRUPT
        // --------------------------------

        #10;
        irq_enable = 1'b1;


        // --------------------------------
        // TEST 1: DMA DONE
        // --------------------------------

        #20;
        dma_done = 1'b1;

        #10;
        dma_done = 1'b0;


        // --------------------------------
        // CLEAR INTERRUPT
        // --------------------------------

        #20;
        irq_clear = 1'b1;

        #10;
        irq_clear = 1'b0;


        // --------------------------------
        // TEST 2: DMA ERROR
        // --------------------------------

        #20;
        dma_error = 1'b1;

        #10;
        dma_error = 1'b0;


        // --------------------------------
        // CLEAR INTERRUPT
        // --------------------------------

        #20;
        irq_clear = 1'b1;

        #10;
        irq_clear = 1'b0;


        // --------------------------------
        // TEST 3: INTERRUPT DISABLED
        // --------------------------------

        #20;
        irq_enable = 1'b0;

        dma_done = 1'b1;

        #10;
        dma_done = 1'b0;


        #30;

        $finish;

    end

endmodule
