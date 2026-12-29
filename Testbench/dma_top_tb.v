`timescale 1ns / 1ps

module dma_top_tb;

    //==================================================
    // 1. CLOCK AND RESET
    //==================================================

    reg PCLK;
    reg PRESETn;

    //==================================================
    // 2. APB MASTER SIGNALS
    //==================================================

    reg PSEL;
    reg PENABLE;
    reg PWRITE;
    reg [11:0] PADDR;
    reg [31:0] PWDATA;

    wire [31:0] PRDATA;
    wire PREADY;
    wire PSLVERR;

    //==================================================
    // 3. DMA CONTROL SIGNALS
    //==================================================

    reg [1:0] dma_direction;
    reg dma_request;
    reg cpu_bus_idle;

    //==================================================
    // 4. MEMORY READ INTERFACE
    //==================================================

    wire m_read_req;
    wire [31:0] m_read_addr;

    reg [31:0] m_read_data;
    reg m_read_valid;

    //==================================================
    // 5. MEMORY WRITE INTERFACE
    //==================================================

    wire m_write_req;
    wire [31:0] m_write_addr;
    wire [31:0] m_write_data;

    reg m_write_ready;

    //==================================================
    // 6. PERIPHERAL WRITE INTERFACE
    //==================================================

    wire peripheral_write_req;
    wire [31:0] peripheral_write_addr;
    wire [31:0] peripheral_write_data;

    reg peripheral_ready;

    //==================================================
    // 7. INTERRUPT AND DMA STATUS
    //==================================================

    reg irq_clear;

    wire DMA_IRQ;
    wire dma_busy;
    wire dma_done;
    wire dma_error;

    //==================================================
    // 8. MEMORY MODEL AND TEST VARIABLES
    //==================================================

    reg pending_read;
    reg [31:0] pending_addr;

    reg [31:0] destination_mem [0:3];
    reg [31:0] peripheral_history [0:3];
    reg [31:0] expected_data [0:3];

    integer read_count;
    integer mem_count;
    integer per_count;

    integer passed;
    integer failed;
    integer errors;
    integer cycles;
    integer i;

    //==================================================
    // 9. DEVICE UNDER TEST
    //==================================================

    dma_top DUT (
        .PCLK(PCLK),
        .PRESETn(PRESETn),

        // APB
        .PSEL(PSEL),
        .PENABLE(PENABLE),
        .PWRITE(PWRITE),
        .PADDR(PADDR),
        .PWDATA(PWDATA),
        .PRDATA(PRDATA),
        .PREADY(PREADY),
        .PSLVERR(PSLVERR),

        // DMA controls
        .dma_direction(dma_direction),
        .dma_request(dma_request),
        .cpu_bus_idle(cpu_bus_idle),

        // Memory read
        .m_read_req(m_read_req),
        .m_read_addr(m_read_addr),
        .m_read_data(m_read_data),
        .m_read_valid(m_read_valid),

        // Memory write
        .m_write_req(m_write_req),
        .m_write_addr(m_write_addr),
        .m_write_data(m_write_data),
        .m_write_ready(m_write_ready),

        // Peripheral write
        .peripheral_write_req(peripheral_write_req),
        .peripheral_write_addr(peripheral_write_addr),
        .peripheral_write_data(peripheral_write_data),
        .peripheral_ready(peripheral_ready),

        // Interrupt
        .irq_clear(irq_clear),
        .DMA_IRQ(DMA_IRQ),

        // Status
        .dma_busy(dma_busy),
        .dma_done(dma_done),
        .dma_error(dma_error)
    );

    //==================================================
    // 10. CLOCK GENERATION
    //==================================================

    initial begin
        PCLK = 1'b0;
        forever #5 PCLK = ~PCLK;
    end

    //==================================================
    // 11. APB WRITE TASK
    //==================================================

    task apb_write;
        input [11:0] address;
        input [31:0] value;

        begin
            // Setup phase
            @(negedge PCLK);

            PSEL    = 1'b1;
            PENABLE = 1'b0;
            PWRITE  = 1'b1;
            PADDR   = address;
            PWDATA  = value;

            // Access phase
            @(negedge PCLK);

            PENABLE = 1'b1;

            // Complete access
            @(negedge PCLK);

            PSEL    = 1'b0;
            PENABLE = 1'b0;
            PWRITE  = 1'b0;
            PADDR   = 12'b0;
            PWDATA  = 32'b0;

            // Allow the registered APB write pulse
            // to be consumed by dma_register.
            repeat (2) @(negedge PCLK);

            if (PSLVERR !== 1'b0) begin
                $display(
                    "APB WRITE ERROR: addr=%03h",
                    address
                );
                errors = errors + 1;
            end

            $display(
                "[%0t] APB WRITE: addr=%03h data=%08h",
                $time, address, value
            );
        end
    endtask

    //==================================================
    // 12. APB READ AND CHECK TASK
    //==================================================

    task apb_read_check;
        input [11:0] address;
        input [31:0] expected;

        reg [31:0] actual;

        begin
            // Setup phase
            @(negedge PCLK);

            PSEL    = 1'b1;
            PENABLE = 1'b0;
            PWRITE  = 1'b0;
            PADDR   = address;
            PWDATA  = 32'b0;

            // Access phase
            @(negedge PCLK);

            PENABLE = 1'b1;

            // Allow PRDATA to update.
            @(posedge PCLK);
            #1;

            actual = PRDATA;

            $display(
                "[%0t] APB READ: addr=%03h data=%08h expected=%08h",
                $time, address, actual, expected
            );

            if (actual !== expected) begin
                $display(
                    "ERROR: Readback mismatch at address %03h",
                    address
                );

                errors = errors + 1;
            end

            if (PREADY !== 1'b1) begin
                $display("ERROR: PREADY is not high");
                errors = errors + 1;
            end

            if (PSLVERR !== 1'b0) begin
                $display("ERROR: PSLVERR asserted");
                errors = errors + 1;
            end

            // End transaction
            @(negedge PCLK);

            PSEL    = 1'b0;
            PENABLE = 1'b0;
            PADDR   = 12'b0;

            repeat (1) @(negedge PCLK);
        end
    endtask

    //==================================================
    // 13. SOURCE MEMORY MODEL
    //
    // 1000 -> 11111111
    // 1004 -> 22222222
    // 1008 -> 33333333
    // 100C -> 44444444
    //==================================================

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            pending_read <= 1'b0;
            pending_addr <= 32'b0;

            m_read_valid <= 1'b0;
            m_read_data  <= 32'b0;
        end
        else begin
            // One-cycle response to a read request.
            m_read_valid <= pending_read;

            pending_read <= m_read_req;

            if (m_read_req)
                pending_addr <= m_read_addr;

            if (pending_read) begin
                case (pending_addr)

                    32'h00001000:
                        m_read_data <= 32'h11111111;

                    32'h00001004:
                        m_read_data <= 32'h22222222;

                    32'h00001008:
                        m_read_data <= 32'h33333333;

                    32'h0000100C:
                        m_read_data <= 32'h44444444;

                    default:
                        m_read_data <= 32'hDEADBEEF;

                endcase
            end
        end
    end

    //==================================================
    // 14. MONITOR MEMORY AND PERIPHERAL TRANSACTIONS
    //==================================================

    always @(posedge PCLK) begin
        if (PRESETn) begin

            if (m_read_req)
                read_count = read_count + 1;

            // Memory-to-Memory writes
            if (m_write_req && m_write_ready) begin

                $display(
                    "[%0t] M2M WRITE: addr=%08h data=%08h",
                    $time, m_write_addr, m_write_data
                );

                case (m_write_addr)

                    32'h00002000: begin
                        destination_mem[0] = m_write_data;
                        mem_count = mem_count + 1;
                    end

                    32'h00002004: begin
                        destination_mem[1] = m_write_data;
                        mem_count = mem_count + 1;
                    end

                    32'h00002008: begin
                        destination_mem[2] = m_write_data;
                        mem_count = mem_count + 1;
                    end

                    32'h0000200C: begin
                        destination_mem[3] = m_write_data;
                        mem_count = mem_count + 1;
                    end

                    default: begin
                        $display(
                            "ERROR: Unexpected memory write address %08h",
                            m_write_addr
                        );

                        errors = errors + 1;
                    end

                endcase
            end

            // Memory-to-Peripheral writes
            if (peripheral_write_req && peripheral_ready) begin

                $display(
                    "[%0t] M2P WRITE: addr=%08h data=%08h",
                    $time,
                    peripheral_write_addr,
                    peripheral_write_data
                );

                if (peripheral_write_addr !== 32'h00003000) begin
                    $display(
                        "ERROR: Incorrect peripheral address %08h",
                        peripheral_write_addr
                    );

                    errors = errors + 1;
                end

                if (per_count < 4)
                    peripheral_history[per_count] =
                        peripheral_write_data;

                per_count = per_count + 1;
            end

        end
    end

    //==================================================
    // 15. SET DMA MODE CONDITIONS
    //
    // 00 = Burst
    // 01 = Cycle Steal
    // 10 = Demand
    // 11 = Transparent
    //==================================================

    task set_mode_conditions;
        input [1:0] mode;

        begin
            case (mode)

                // Burst: transfer allowed regardless
                // of CPU bus idle and DMA request.
                2'b00: begin
                    dma_request = 1'b0;
                    cpu_bus_idle = 1'b0;
                end

                // Cycle Steal: must not depend on
                // cpu_bus_idle.
                2'b01: begin
                    dma_request = 1'b0;
                    cpu_bus_idle = 1'b0;
                end

                // Demand: DMA request must be high.
                2'b10: begin
                    dma_request = 1'b1;
                    cpu_bus_idle = 1'b0;
                end

                // Transparent: CPU bus must be idle.
                2'b11: begin
                    dma_request = 1'b0;
                    cpu_bus_idle = 1'b1;
                end

            endcase
        end
    endtask

    //==================================================
    // 16. RUN ONE DMA TRANSFER
    //==================================================

    task run_transfer;
        input [1:0] mode;
        input [1:0] direction;

        reg [31:0] control_value;

        begin

            $display("");
            $display("========================================");
            $display(
                "TEST: MODE=%b DIRECTION=%b",
                mode, direction
            );
            $display("========================================");

            @(negedge PCLK);

            dma_direction = direction;
            set_mode_conditions(mode);

            // Reset counters for this transfer.
            read_count = 0;
            mem_count  = 0;
            per_count  = 0;
            errors     = 0;

            for (i = 0; i < 4; i = i + 1) begin
                destination_mem[i] = 32'b0;
                peripheral_history[i] = 32'b0;
            end

            // ------------------------------------------
            // Configure DMA through APB
            // ------------------------------------------

            apb_write(12'h004, 32'h00001000);

            if (direction == 2'b00)
                apb_write(12'h008, 32'h00002000);
            else
                apb_write(12'h008, 32'h00003000);

            // 16 bytes = four 32-bit words.
            apb_write(12'h00C, 32'h00000010);

            // ------------------------------------------
            // Check APB readback
            // ------------------------------------------

            apb_read_check(
                12'h004,
                32'h00001000
            );

            if (direction == 2'b00)
                apb_read_check(
                    12'h008,
                    32'h00002000
                );
            else
                apb_read_check(
                    12'h008,
                    32'h00003000
                );

            apb_read_check(
                12'h00C,
                32'h00000010
            );

            // ------------------------------------------
            // Start DMA
            //
            // Bit 3 = IRQ enable
            // Bit 2 = Start
            // Bits 1:0 = DMA mode
            // ------------------------------------------

            control_value = 32'h0000000C | {30'b0, mode};

            apb_write(
                12'h000,
                control_value
            );

            // ------------------------------------------
            // Wait for DMA completion or error
            // ------------------------------------------

            cycles = 0;

            while (
                !dma_done &&
                !dma_error &&
                cycles < 150
            ) begin
                @(negedge PCLK);
                cycles = cycles + 1;
            end

            #1;

            // ------------------------------------------
            // Check completion
            // ------------------------------------------

            if (dma_error) begin

                $display(
                    "FAIL: dma_error asserted for mode=%b direction=%b",
                    mode, direction
                );

                failed = failed + 1;

            end
            else if (!dma_done) begin

                $display(
                    "FAIL: DMA timeout for mode=%b direction=%b",
                    mode, direction
                );

                failed = failed + 1;

            end
            else begin

                // Allow the registered peripheral output to complete.
                if (direction == 2'b01) begin
                    repeat (2) @(negedge PCLK);
                    #1;
                end

                expected_data[0] = 32'h11111111;
                expected_data[1] = 32'h22222222;
                expected_data[2] = 32'h33333333;
                expected_data[3] = 32'h44444444;

                // Check source read count.
                if (read_count != 4) begin
                    $display(
                        "ERROR: Expected 4 read requests, got %0d",
                        read_count
                    );

                    errors = errors + 1;
                end

                // --------------------------------------
                // M2M validation
                // --------------------------------------

                if (direction == 2'b00) begin

                    if (mem_count != 4 || per_count != 0) begin
                        $display(
                            "ERROR: Incorrect M2M write counts. Memory=%0d Peripheral=%0d",
                            mem_count, per_count
                        );

                        errors = errors + 1;
                    end

                    for (i = 0; i < 4; i = i + 1) begin

                        $display(
                            "M2M CHECK: word=%0d actual=%08h expected=%08h",
                            i,
                            destination_mem[i],
                            expected_data[i]
                        );

                        if (
                            destination_mem[i] !==
                            expected_data[i]
                        ) begin

                            $display(
                                "ERROR: M2M data mismatch at word %0d",
                                i
                            );

                            errors = errors + 1;
                        end

                    end
                end

                // --------------------------------------
                // M2P validation
                // --------------------------------------

                else if (direction == 2'b01) begin

                    if (per_count != 4 || mem_count != 0) begin
                        $display(
                            "ERROR: Incorrect M2P write counts. Peripheral=%0d Memory=%0d",
                            per_count, mem_count
                        );

                        errors = errors + 1;
                    end

                    for (i = 0; i < 4; i = i + 1) begin

                        $display(
                            "M2P CHECK: word=%0d actual=%08h expected=%08h",
                            i,
                            peripheral_history[i],
                            expected_data[i]
                        );

                        if (
                            peripheral_history[i] !==
                            expected_data[i]
                        ) begin

                            $display(
                                "ERROR: M2P data mismatch at word %0d",
                                i
                            );

                            errors = errors + 1;
                        end

                    end
                end

                // --------------------------------------
                // Test result
                // --------------------------------------

                if (errors == 0) begin

                    $display(
                        "PASS: MODE=%b DIRECTION=%b",
                        mode, direction
                    );

                    passed = passed + 1;

                end
                else begin

                    $display(
                        "FAIL: MODE=%b DIRECTION=%b ERRORS=%0d",
                        mode, direction, errors
                    );

                    failed = failed + 1;

                end

            end

            // Clear interrupt between transfers.
            @(negedge PCLK);
            irq_clear = 1'b1;

            @(negedge PCLK);
            irq_clear = 1'b0;

            repeat (3) @(negedge PCLK);

        end
    endtask

    //==================================================
    // 17. MAIN TEST SEQUENCE
    //==================================================

    initial begin

        PRESETn = 1'b0;

        PSEL    = 1'b0;
        PENABLE = 1'b0;
        PWRITE  = 1'b0;
        PADDR   = 12'b0;
        PWDATA  = 32'b0;

        dma_direction = 2'b00;
        dma_request   = 1'b0;
        cpu_bus_idle  = 1'b0;

        m_read_data  = 32'b0;
        m_read_valid = 1'b0;
        pending_read = 1'b0;
        pending_addr = 32'b0;

        m_write_ready = 1'b1;
        peripheral_ready = 1'b1;

        irq_clear = 1'b0;

        read_count = 0;
        mem_count  = 0;
        per_count  = 0;

        passed = 0;
        failed = 0;
        errors = 0;
        cycles = 0;

        for (i = 0; i < 4; i = i + 1) begin
            destination_mem[i] = 32'b0;
            peripheral_history[i] = 32'b0;
            expected_data[i] = 32'b0;
        end

        $display("");
        $display("########################################");
        $display(" DMA TOP TESTBENCH");
        $display(" APB SLAVE INTERFACE + DMA REGISTER");
        $display("########################################");

        // Reset
        repeat (3) @(negedge PCLK);

        PRESETn = 1'b1;

        repeat (2) @(negedge PCLK);

        // =============================================
        // MEMORY-TO-MEMORY: ALL FOUR MODES
        // =============================================

        run_transfer(2'b00, 2'b00); // Burst
        run_transfer(2'b01, 2'b00); // Cycle Steal
        run_transfer(2'b10, 2'b00); // Demand
        run_transfer(2'b11, 2'b00); // Transparent

        // =============================================
        // MEMORY-TO-PERIPHERAL: ALL FOUR MODES
        // =============================================

        run_transfer(2'b00, 2'b01); // Burst
        run_transfer(2'b01, 2'b01); // Cycle Steal
        run_transfer(2'b10, 2'b01); // Demand
        run_transfer(2'b11, 2'b01); // Transparent

        // =============================================
        // FINAL SUMMARY
        // =============================================

        $display("");
        $display("########################################");
        $display(" FINAL TEST SUMMARY");
        $display("########################################");

        $display("Total tests expected = 8");
        $display("Passed               = %0d", passed);
        $display("Failed               = %0d", failed);

        if (passed == 8 && failed == 0)
            $display("RESULT: ALL EIGHT TESTS PASSED");
        else
            $display("RESULT: ONE OR MORE TESTS FAILED");

        $display("########################################");

        #20;
        $finish;

    end

    //==================================================
    // 18. GLOBAL SIMULATION TIMEOUT
    //==================================================

    initial begin
        #20000;

        $display("");
        $display("ERROR: Global simulation timeout.");

        $finish;
    end

    //==================================================
    // 19. WAVEFORM MONITOR
    //==================================================

    initial begin
        $monitor(
            "T=%0t APB_SEL=%b APB_EN=%b APB_WR=%b APB_ADDR=%03h PRDATA=%08h | RREQ=%b RADDR=%08h | WREQ=%b WADDR=%08h WDATA=%08h | BUSY=%b DONE=%b ERROR=%b IRQ=%b",
            $time,
            PSEL,
            PENABLE,
            PWRITE,
            PADDR,
            PRDATA,
            m_read_req,
            m_read_addr,
            m_write_req,
            m_write_addr,
            m_write_data,
            dma_busy,
            dma_done,
            dma_error,
            DMA_IRQ
        );
    end

endmodule
