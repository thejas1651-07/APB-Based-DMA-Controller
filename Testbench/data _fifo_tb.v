
`timescale 1ns / 1ps

module data_fifo_tb;

    reg PCLK;
    reg PRESETn;

    reg write_en;
    reg [31:0] write_data;
    reg read_en;

    wire [31:0] read_data;
    wire fifo_status;

    // FIFO instantiation
    data_fifo DUT (
        .PCLK(PCLK),
        .PRESETn(PRESETn),
        .write_en(write_en),
        .write_data(write_data),
        .read_en(read_en),
        .read_data(read_data),
        .fifo_status(fifo_status)
    );

    // Clock generation: 10 ns period
    initial begin
        PCLK = 1'b0;
        forever #5 PCLK = ~PCLK;
    end

    initial begin
        // Initialize
        PRESETn    = 1'b0;
        write_en   = 1'b0;
        write_data = 32'h00000000;
        read_en    = 1'b0;

        // Reset
        repeat (2) @(negedge PCLK);
        PRESETn = 1'b1;

        // ----------------------------------
        // Write four words
        // ----------------------------------
        $display("Writing four FIFO words");

        @(negedge PCLK);
        write_en   = 1'b1;
        write_data = 32'h11111111;

        @(negedge PCLK);
        write_data = 32'h22222222;

        @(negedge PCLK);
        write_data = 32'h33333333;

        @(negedge PCLK);
        write_data = 32'h44444444;

        // Fourth write completes at next rising edge
        @(negedge PCLK);
        write_en = 1'b0;

        // Check FULL after four writes
        #1;
        if (fifo_status === 1'b1)
            $display("PASS: FIFO FULL after four writes");
        else
            $display("FAIL: FIFO FULL did not assert");

        // ----------------------------------
        // Read four words
        // ----------------------------------
        $display("\nReading FIFO data");

        @(negedge PCLK);
        read_en = 1'b1;

        repeat (4) begin
            @(posedge PCLK);
            #1;
            $display("Read data = %08h, FIFO FULL = %b",
                     read_data, fifo_status);
        end

        @(negedge PCLK);
        read_en = 1'b0;

        // FIFO should now be empty, therefore not full
        #1;
        if (fifo_status === 1'b0)
            $display("\nPASS: FIFO FULL cleared after reading");
        else
            $display("\nFAIL: FIFO FULL did not clear");

        #10;
        $finish;
    end

endmodule
