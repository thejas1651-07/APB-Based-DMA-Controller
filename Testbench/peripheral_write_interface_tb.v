`timescale 1ns / 1ps

module peripheral_write_interface_tb;

    reg clk;
    reg reset_n;

    reg        p_write_req;
    reg [31:0] p_write_addr;
    reg [31:0] p_write_data;
    reg        peripheral_ready;

    wire        peripheral_write_req;
    wire [31:0] peripheral_write_addr;
    wire [31:0] peripheral_write_data;
    wire        p_write_ready;

    reg [31:0] expected_data [0:3];

    integer transfer_count;
    integer errors;
    integer i;

    //==================================================
    // DUT
    //==================================================

    peripheral_write_interface DUT (
        .clk                  (clk),
        .reset_n              (reset_n),

        .p_write_req          (p_write_req),
        .p_write_addr         (p_write_addr),
        .p_write_data         (p_write_data),

        .peripheral_ready     (peripheral_ready),

        .peripheral_write_req (peripheral_write_req),
        .peripheral_write_addr(peripheral_write_addr),
        .peripheral_write_data(peripheral_write_data),

        .p_write_ready        (p_write_ready)
    );

    //==================================================
    // CLOCK
    //==================================================

    initial begin
        clk = 1'b0;
        forever #5 clk = ~clk;
    end

    //==================================================
    // MONITOR ACCEPTED PERIPHERAL TRANSFERS
    //==================================================

    always @(posedge clk) begin
        if (reset_n &&
            peripheral_write_req &&
            peripheral_ready) begin

            $display(
                "[%0t] TRANSFER %0d: ADDR=%08h DATA=%08h",
                $time,
                transfer_count + 1,
                peripheral_write_addr,
                peripheral_write_data
            );

            if (peripheral_write_addr !== 32'h00003000) begin
                $display("ERROR: Incorrect peripheral address");
                errors = errors + 1;
            end

            if (transfer_count < 4) begin
                if (peripheral_write_data !==
                    expected_data[transfer_count]) begin

                    $display(
                        "ERROR: Expected %08h, received %08h",
                        expected_data[transfer_count],
                        peripheral_write_data
                    );

                    errors = errors + 1;
                end
            end
            else begin
                $display("ERROR: Unexpected extra transfer");
                errors = errors + 1;
            end

            transfer_count = transfer_count + 1;
        end
    end

    //==================================================
    // SEND ONE WORD TO THE INTERFACE
    //==================================================

    task send_word;
        input [31:0] data;
        begin
            // Present request and data.
            @(negedge clk);
            p_write_req  = 1'b1;
            p_write_addr = 32'h00003000;
            p_write_data = data;

            // Wait for the interface to accept the input.
            while (p_write_ready !== 1'b1)
                @(negedge clk);

            // The interface captures the input at this edge.
            @(posedge clk);
            #1;

            // Deassert request after acceptance.
            @(negedge clk);
            p_write_req = 1'b0;
        end
    endtask

    //==================================================
    // MAIN TEST
    //==================================================

    initial begin

        // Initialize signals.
        reset_n          = 1'b0;
        p_write_req      = 1'b0;
        p_write_addr     = 32'h00003000;
        p_write_data     = 32'b0;
        peripheral_ready = 1'b0;

        transfer_count = 0;
        errors = 0;

        expected_data[0] = 32'h11111111;
        expected_data[1] = 32'h22222222;
        expected_data[2] = 32'h33333333;
        expected_data[3] = 32'h44444444;

        $display("");
        $display("========================================");
        $display("PERIPHERAL WRITE INTERFACE TEST");
        $display("Fixed address: 0x00003000");
        $display("========================================");

        // Reset.
        repeat (3) @(negedge clk);
        reset_n = 1'b1;

        // Send the first word while the peripheral
        // is not ready. The interface should buffer it.
        send_word(32'h11111111);

        // Keep the peripheral not ready for three cycles.
        repeat (3) begin
            @(negedge clk);

            if (peripheral_write_req !== 1'b1) begin
                $display("ERROR: Pending request was lost");
                errors = errors + 1;
            end

            if (peripheral_write_data !== 32'h11111111) begin
                $display("ERROR: Pending data changed");
                errors = errors + 1;
            end

            if (peripheral_write_addr !== 32'h00003000) begin
                $display("ERROR: Peripheral address changed");
                errors = errors + 1;
            end

            $display(
                "[%0t] NOT READY: REQ=%b ADDR=%08h DATA=%08h",
                $time,
                peripheral_write_req,
                peripheral_write_addr,
                peripheral_write_data
            );
        end

        // Allow the peripheral to accept transfers.
        @(negedge clk);
        peripheral_ready = 1'b1;

        // Send the remaining three words.
        send_word(32'h22222222);
        send_word(32'h33333333);
        send_word(32'h44444444);

        // Wait for all pending transfers to complete.
        i = 0;
        while ((transfer_count < 4) && (i < 20)) begin
            @(negedge clk);
            i = i + 1;
        end

        // Allow monitor updates to settle.
        @(negedge clk);

        $display("");
        $display("========================================");
        $display("TEST SUMMARY");
        $display("Expected transfers = 4");
        $display("Actual transfers   = %0d", transfer_count);
        $display("Errors             = %0d", errors);

        if ((transfer_count == 4) && (errors == 0))
            $display("RESULT: TEST PASSED");
        else
            $display("RESULT: TEST FAILED");

        $display("========================================");

        $finish;
    end

    //==================================================
    // TIMEOUT
    //==================================================

    initial begin
        #2000;
        $display("ERROR: Testbench timeout");
        $finish;
    end

endmodule
