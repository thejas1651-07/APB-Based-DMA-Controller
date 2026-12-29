`timescale 1ns / 1ps

module dma_fsm_tb;

    reg PCLK, PRESETn;
    reg dma_start;
    reg [1:0] dma_mode, dma_direction;
    reg dma_request, cpu_bus_idle;
    reg [31:0] src_addr, dst_addr, transfer_len;

    wire m_read_req;
    wire [31:0] m_read_addr;
    reg [31:0] m_read_data;
    reg m_read_valid;

    wire m_write_req;
    wire [31:0] m_write_addr, m_write_data;
    reg m_write_ready;

    wire p_write_req;
    wire [31:0] p_write_addr, p_write_data;
    reg p_write_ready;

    wire fifo_write_en;
    wire [31:0] fifo_write_data;
    wire fifo_read_en;
    wire [31:0] fifo_read_data;
    wire fifo_status;

    wire dma_busy, dma_done, dma_error;

    reg [31:0] mem_dest [0:3];
    reg [31:0] periph_history [0:3];

    reg pending_read;
    reg [31:0] pending_read_addr;

    integer read_count;
    integer mem_count;
    integer per_count;
    integer test_number;
    integer cycles;
    integer passed;
    integer failed;
    integer i;
    integer errors;

    reg [31:0] expected_data [0:3];

    // ------------------------------------------------
    // Clock: 100 MHz
    // ------------------------------------------------
    initial begin
        PCLK = 1'b0;
        forever #5 PCLK = ~PCLK;
    end

    // ------------------------------------------------
    // FSM DUT
    // ------------------------------------------------
    dma_fsm DUT (
        .PCLK(PCLK),
        .PRESETn(PRESETn),
        .dma_start(dma_start),
        .dma_mode(dma_mode),
        .dma_request(dma_request),
        .cpu_bus_idle(cpu_bus_idle),
        .dma_direction(dma_direction),
        .src_addr(src_addr),
        .dst_addr(dst_addr),
        .transfer_len(transfer_len),

        .m_read_req(m_read_req),
        .m_read_addr(m_read_addr),
        .m_read_data(m_read_data),
        .m_read_valid(m_read_valid),

        .m_write_req(m_write_req),
        .m_write_addr(m_write_addr),
        .m_write_data(m_write_data),
        .m_write_ready(m_write_ready),

        .p_write_req(p_write_req),
        .p_write_addr(p_write_addr),
        .p_write_data(p_write_data),
        .p_write_ready(p_write_ready),

        .fifo_write_en(fifo_write_en),
        .fifo_write_data(fifo_write_data),
        .fifo_read_en(fifo_read_en),
        .fifo_read_data(fifo_read_data),
        .fifo_status(fifo_status),

        .dma_busy(dma_busy),
        .dma_done(dma_done),
        .dma_error(dma_error)
    );

    // ------------------------------------------------
    // Existing synchronous 4 x 32-bit FIFO
    // ------------------------------------------------
    data_fifo u_fifo (
        .PCLK(PCLK),
        .PRESETn(PRESETn),
        .write_en(fifo_write_en),
        .write_data(fifo_write_data),
        .read_en(fifo_read_en),
        .read_data(fifo_read_data),
        .fifo_status(fifo_status)
    );

    // ------------------------------------------------
    // Source memory model
    // One-cycle pending read response
    // ------------------------------------------------
    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            m_read_valid    <= 1'b0;
            m_read_data     <= 32'b0;
            pending_read    <= 1'b0;
            pending_read_addr <= 32'b0;
        end
        else begin
            m_read_valid <= pending_read;
            pending_read <= m_read_req;

            if (m_read_req)
                pending_read_addr <= m_read_addr;

            if (pending_read) begin
                case (pending_read_addr)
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

    // ------------------------------------------------
    // Monitor accepted reads and destination writes
    // ------------------------------------------------
    always @(posedge PCLK) begin
        if (PRESETn) begin

            if (m_read_req) begin
                read_count = read_count + 1;

                $display(
                    "%0t READ  addr=%08h",
                    $time, m_read_addr
                );
            end

            if (m_write_req && m_write_ready) begin
                mem_count = mem_count + 1;

                $display(
                    "%0t M2M WRITE addr=%08h data=%08h",
                    $time, m_write_addr, m_write_data
                );

                case (m_write_addr)
                    32'h00002000:
                        mem_dest[0] = m_write_data;

                    32'h00002004:
                        mem_dest[1] = m_write_data;

                    32'h00002008:
                        mem_dest[2] = m_write_data;

                    32'h0000200C:
                        mem_dest[3] = m_write_data;

                    default: begin
                        $display(
                            "ERROR: Unexpected memory destination %08h",
                            m_write_addr
                        );
                        errors = errors + 1;
                    end
                endcase
            end

            if (p_write_req && p_write_ready) begin
                $display(
                    "%0t M2P WRITE addr=%08h data=%08h",
                    $time, p_write_addr, p_write_data
                );

                if (p_write_addr != 32'h00003000) begin
                    $display("ERROR: Incorrect peripheral address");
                    errors = errors + 1;
                end

                if (per_count < 4)
                    periph_history[per_count] = p_write_data;

                per_count = per_count + 1;
            end

            // Check inactive destination path throughout transfer.
            if (dma_busy && dma_direction == 2'b00) begin
                if (p_write_req || p_write_addr != 0 ||
                    p_write_data != 0) begin
                    $display("ERROR: Peripheral path active during M2M");
                    errors = errors + 1;
                end
            end

            if (dma_busy && dma_direction == 2'b01) begin
                if (m_write_req || m_write_addr != 0 ||
                    m_write_data != 0) begin
                    $display("ERROR: Memory-write path active during M2P");
                    errors = errors + 1;
                end
            end

        end
    end

    // ------------------------------------------------
    // Configure mode inputs
    // ------------------------------------------------
    task configure_mode;
        input [1:0] mode;
        begin
            dma_mode = mode;

            // Burst: transfer proceeds without either condition.
            // Cycle Steal: must not depend on CPU idle.
            // Demand: request remains asserted for this test.
            // Transparent: CPU idle remains asserted for this test.
            case (mode)
                2'b00: begin
                    dma_request = 1'b0;
                    cpu_bus_idle = 1'b0;
                end

                2'b01: begin
                    dma_request = 1'b0;
                    cpu_bus_idle = 1'b0;
                end

                2'b10: begin
                    dma_request = 1'b1;
                    cpu_bus_idle = 1'b0;
                end

                2'b11: begin
                    dma_request = 1'b0;
                    cpu_bus_idle = 1'b1;
                end
            endcase
        end
    endtask

    // ------------------------------------------------
    // Run one transfer and check all four words
    // direction 00 = M2M
    // direction 01 = M2P
    // ------------------------------------------------
    task run_transfer;
        input [1:0] mode;
        input [1:0] direction;

        begin
            @(negedge PCLK);

            configure_mode(mode);
            dma_direction = direction;

            src_addr     = 32'h00001000;
            transfer_len = 32'h00000010;

            if (direction == 2'b00)
                dst_addr = 32'h00002000;
            else
                dst_addr = 32'h00003000;

            read_count = 0;
            mem_count  = 0;
            per_count  = 0;
            errors     = 0;

            for (i = 0; i < 4; i = i + 1) begin
                mem_dest[i]      = 32'b0;
                periph_history[i] = 32'b0;
            end

            $display("");
            $display("========================================");
            $display("TEST mode=%b direction=%b", mode, direction);
            $display("========================================");

            // One-clock start pulse
            dma_start = 1'b1;
            @(negedge PCLK);
            dma_start = 1'b0;

            cycles = 0;

            while (!dma_done && !dma_error && cycles < 100) begin
                @(negedge PCLK);
                cycles = cycles + 1;
            end

            #1;

            if (dma_error) begin
                $display("FAIL: dma_error asserted");
                failed = failed + 1;
            end
            else if (!dma_done) begin
                $display("FAIL: Timeout waiting for dma_done");
                failed = failed + 1;
            end
            else begin
                if (read_count != 4) begin
                    $display(
                        "ERROR: Expected 4 reads, got %0d",
                        read_count
                    );
                    errors = errors + 1;
                end

                if (direction == 2'b00) begin
                    if (mem_count != 4) begin
                        $display(
                            "ERROR: Expected 4 memory writes, got %0d",
                            mem_count
                        );
                        errors = errors + 1;
                    end

                    if (per_count != 0) begin
                        $display("ERROR: Unexpected peripheral writes");
                        errors = errors + 1;
                    end

                    for (i = 0; i < 4; i = i + 1) begin
                        case (i)
                            0: expected_data[i] = 32'h11111111;
                            1: expected_data[i] = 32'h22222222;
                            2: expected_data[i] = 32'h33333333;
                            3: expected_data[i] = 32'h44444444;
                        endcase

                        $display(
                            "M2M RESULT: addr=%08h data=%08h",
                            32'h00002000 + (i * 4),
                            mem_dest[i]
                        );

                        if (mem_dest[i] !== expected_data[i]) begin
                            $display("ERROR: M2M word %0d mismatch", i);
                            errors = errors + 1;
                        end
                    end
                end
                else begin
                    if (per_count != 4) begin
                        $display(
                            "ERROR: Expected 4 peripheral writes, got %0d",
                            per_count
                        );
                        errors = errors + 1;
                    end

                    if (mem_count != 0) begin
                        $display("ERROR: Unexpected memory writes");
                        errors = errors + 1;
                    end

                    for (i = 0; i < 4; i = i + 1) begin
                        case (i)
                            0: expected_data[i] = 32'h11111111;
                            1: expected_data[i] = 32'h22222222;
                            2: expected_data[i] = 32'h33333333;
                            3: expected_data[i] = 32'h44444444;
                        endcase

                        $display(
                            "M2P RESULT: addr=00003000 data=%08h",
                            periph_history[i]
                        );

                        if (periph_history[i] !== expected_data[i]) begin
                            $display("ERROR: M2P word %0d mismatch", i);
                            errors = errors + 1;
                        end
                    end
                end

                if (errors == 0) begin
                    $display("PASS: mode=%b direction=%b", mode, direction);
                    passed = passed + 1;
                end
                else begin
                    $display(
                        "FAIL: mode=%b direction=%b errors=%0d",
                        mode, direction, errors
                    );
                    failed = failed + 1;
                end
            end

            // Allow DONE to return to IDLE before next test.
            repeat (2) @(negedge PCLK);
        end
    endtask

    // ------------------------------------------------
    // Main test sequence: all 8 combinations
    // ------------------------------------------------
    initial begin
        PRESETn = 1'b0;
        dma_start = 1'b0;
        dma_mode = 2'b00;
        dma_direction = 2'b00;
        dma_request = 1'b0;
        cpu_bus_idle = 1'b0;

        src_addr = 32'h00001000;
        dst_addr = 32'h00002000;
        transfer_len = 32'h00000010;

        m_read_data = 32'b0;
        m_read_valid = 1'b0;
        pending_read = 1'b0;
        pending_read_addr = 32'b0;

        m_write_ready = 1'b1;
        p_write_ready = 1'b1;

        read_count = 0;
        mem_count = 0;
        per_count = 0;
        passed = 0;
        failed = 0;
        errors = 0;

        for (i = 0; i < 4; i = i + 1) begin
            mem_dest[i] = 32'b0;
            periph_history[i] = 32'b0;
            expected_data[i] = 32'b0;
        end

        repeat (3) @(negedge PCLK);
        PRESETn = 1'b1;
        repeat (2) @(negedge PCLK);

        // Memory-to-Memory: all four modes
        run_transfer(2'b00, 2'b00);
        run_transfer(2'b01, 2'b00);
        run_transfer(2'b10, 2'b00);
        run_transfer(2'b11, 2'b00);

        // Memory-to-Peripheral: all four modes
        run_transfer(2'b00, 2'b01);
        run_transfer(2'b01, 2'b01);
        run_transfer(2'b10, 2'b01);
        run_transfer(2'b11, 2'b01);

        $display("");
        $display("========================================");
        $display("FINAL SUMMARY");
        $display("Passed tests = %0d", passed);
        $display("Failed tests = %0d", failed);

        if (passed == 8 && failed == 0)
            $display("ALL EIGHT TESTS PASSED");
        else
            $display("SOME TESTS FAILED - CHECK ERRORS ABOVE");

        $display("========================================");

        $finish;
    end

endmodule
