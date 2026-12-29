`timescale 1ns / 1ps

module memory_read_interface_tb;

    reg PCLK;
    reg PRESETn;

    reg read_enable;
    reg read_start;
    reg [31:0] src_addr;
    reg [31:0] transfer_len;

    wire m_read_req;
    wire [31:0] m_read_addr;
    reg [31:0] m_read_data;
    wire m_read_valid;

    wire fifo_write_en;
    wire [31:0] fifo_write_data;
    wire [31:0] fifo_read_data;
    wire fifo_status;
    reg fifo_read_en;

    wire read_done;

    // Clock: 10 ns period
    initial begin
        PCLK = 1'b0;
        forever #5 PCLK = ~PCLK;
    end

    // Memory read interface
    memory_read_interface uut (
        .PCLK(PCLK),
        .PRESETn(PRESETn),
        .read_enable(read_enable),
        .read_start(read_start),
        .src_addr(src_addr),
        .transfer_len(transfer_len),
        .m_read_req(m_read_req),
        .m_read_addr(m_read_addr),
        .m_read_data(m_read_data),
        .m_read_valid(m_read_valid),
        .fifo_write_en(fifo_write_en),
        .fifo_write_data(fifo_write_data),
        .fifo_status(fifo_status),
        .read_done(read_done)
    );

    // FIFO
    data_fifo u_fifo (
        .PCLK(PCLK),
        .PRESETn(PRESETn),
        .write_en(fifo_write_en),
        .write_data(fifo_write_data),
        .read_en(fifo_read_en),
        .read_data(fifo_read_data),
        .fifo_status(fifo_status)
    );

    // Source memory model
    always @(*) begin
        case (m_read_addr)
            32'h00001000: m_read_data = 32'h11111111;
            32'h00001004: m_read_data = 32'h22222222;
            32'h00001008: m_read_data = 32'h33333333;
            32'h0000100C: m_read_data = 32'h44444444;
            default:      m_read_data = 32'h00000000;
        endcase
    end

    // Immediate memory response
    assign m_read_valid = m_read_req;

    // Monitor accepted operations
    always @(posedge PCLK) begin
        if (PRESETn && m_read_req && m_read_valid)
            $display("%0t ns: MEMORY READ addr=%08h data=%08h",
                     $time, m_read_addr, m_read_data);

        if (PRESETn && fifo_write_en)
            $display("%0t ns: FIFO WRITE data=%08h",
                     $time, fifo_write_data);

        if (PRESETn && read_done)
            $display("%0t ns: READ DONE", $time);
    end

    initial begin
        PRESETn      = 1'b0;
        read_enable  = 1'b0;
        read_start   = 1'b0;
        src_addr     = 32'h00001000;
        transfer_len = 32'd16;
        fifo_read_en = 1'b0;

        repeat (2) @(negedge PCLK);
        PRESETn = 1'b1;

        // Start four-word transfer
        @(negedge PCLK);
        read_enable = 1'b1;
        read_start  = 1'b1;

        @(negedge PCLK);
        read_start = 1'b0;

        // Wait until all four words are in the FIFO
        wait (fifo_status == 1'b1);
        $display("%0t ns: FIFO FULL", $time);

        // Read four words from FIFO
        @(negedge PCLK);
        fifo_read_en = 1'b1;

        repeat (4) begin
            @(posedge PCLK);
            #1;
            $display("FIFO READ DATA = %08h", fifo_read_data);
        end

        @(negedge PCLK);
        fifo_read_en = 1'b0;

        #10;
        $display("SIMULATION COMPLETED");
        $finish;
    end

    // Timeout
    initial begin
        #500;
        $display("ERROR: SIMULATION TIMEOUT");
        $finish;
    end

endmodule
