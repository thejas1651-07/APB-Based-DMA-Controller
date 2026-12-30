
`timescale 1ns / 1ps

module dma_mode_controller_tb;

    //====================================================
    // INPUTS
    //====================================================

    reg        PCLK;
    reg        PRESETn;

    reg        dma_start;
    reg  [1:0] dma_mode;

    reg        dma_request;
    reg        cpu_bus_idle;

    reg        transfer_done;

    //====================================================
    // OUTPUTS
    //====================================================

    wire dma_busy;

    wire mode_enable;
    wire burst_active;
    wire cycle_steal_active;
    wire demand_active;
    wire transparent_active;

    //====================================================
    // DUT
    //====================================================

    dma_mode_controller DUT (

        .PCLK(PCLK),
        .PRESETn(PRESETn),

        .dma_start(dma_start),
        .dma_mode(dma_mode),

        .dma_request(dma_request),
        .cpu_bus_idle(cpu_bus_idle),

        .transfer_done(transfer_done),

        .dma_busy(dma_busy),

        .mode_enable(mode_enable),
        .burst_active(burst_active),
        .cycle_steal_active(cycle_steal_active),
        .demand_active(demand_active),
        .transparent_active(transparent_active)

    );

    //====================================================
    // CLOCK: 10 ns PERIOD
    //====================================================

    initial begin
        PCLK = 1'b0;
        forever #5 PCLK = ~PCLK;
    end

    //====================================================
    // START DMA TASK
    //====================================================

    task start_dma;
        input [1:0] mode;
        begin
            @(negedge PCLK);
            dma_mode = mode;
            dma_start = 1'b1;

            @(negedge PCLK);
            dma_start = 1'b0;

            // Allow the controller to activate the mode.
            repeat (2) @(negedge PCLK);
        end
    endtask

    //====================================================
    // COMPLETE DMA TASK
    //====================================================

    task complete_dma;
        begin
            @(negedge PCLK);
            transfer_done = 1'b1;

            @(negedge PCLK);
            transfer_done = 1'b0;

            repeat (2) @(negedge PCLK);
        end
    endtask

    //====================================================
    // WAVEFORM / CONSOLE MONITOR
    //====================================================

    initial begin
        $display("---------------------------------------------------------------");
        $display(" TIME | BUSY | MODE_EN | BURST | CYCLE | DEMAND | TRANSPARENT");
        $display("---------------------------------------------------------------");

        $monitor(
            "%4t |   %b  |    %b    |   %b   |   %b   |   %b    |      %b",
            $time,
            dma_busy,
            mode_enable,
            burst_active,
            cycle_steal_active,
            demand_active,
            transparent_active
        );
    end

    //====================================================
    // MAIN TEST
    //====================================================

    initial begin

        // Initial values
        PRESETn       = 1'b0;
        dma_start     = 1'b0;
        dma_mode      = 2'b00;
        dma_request   = 1'b0;
        cpu_bus_idle  = 1'b0;
        transfer_done = 1'b0;

        // Reset
        repeat (3) @(negedge PCLK);
        PRESETn = 1'b1;

        repeat (2) @(negedge PCLK);

        //================================================
        // TEST 1: BURST MODE (00)
        //================================================

        $display("\n========== TEST 1: BURST MODE ==========");

        start_dma(2'b00);

        repeat (4) @(negedge PCLK);

        complete_dma();

        $display("Burst mode test completed.");

        //================================================
        // TEST 2: CYCLE STEAL MODE (01)
        //================================================

        $display("\n========== TEST 2: CYCLE STEAL MODE ==========");

        start_dma(2'b01);

        // Observe alternating mode_enable pulses.
        repeat (8) @(negedge PCLK);

        complete_dma();

        $display("Cycle steal mode test completed.");

        //================================================
        // TEST 3: DEMAND MODE (10)
        //================================================

        $display("\n========== TEST 3: DEMAND MODE ==========");

        start_dma(2'b10);

        // Request LOW: demand mode should not enable transfer.
        @(negedge PCLK);
        dma_request = 1'b0;

        repeat (3) @(negedge PCLK);

        // Request HIGH: demand mode should enable transfer.
        dma_request = 1'b1;

        repeat (4) @(negedge PCLK);

        // Request LOW again.
        dma_request = 1'b0;

        repeat (3) @(negedge PCLK);

        complete_dma();

        $display("Demand mode test completed.");

        //================================================
        // TEST 4: TRANSPARENT MODE (11)
        //================================================

        $display("\n========== TEST 4: TRANSPARENT MODE ==========");

        start_dma(2'b11);

        // CPU bus busy: transparent mode should not enable.
        @(negedge PCLK);
        cpu_bus_idle = 1'b0;

        repeat (3) @(negedge PCLK);

        // CPU bus idle: transparent mode should enable.
        cpu_bus_idle = 1'b1;

        repeat (4) @(negedge PCLK);

        // CPU bus busy again.
        cpu_bus_idle = 1'b0;

        repeat (3) @(negedge PCLK);

        complete_dma();

        $display("Transparent mode test completed.");

        //================================================
        // FINISH
        //================================================

        $display("\n======================================");
        $display("ALL DMA MODE TESTS COMPLETED");
        $display("======================================");

        #20;
        $finish;

    end

endmodule
