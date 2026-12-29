`timescale 1ns / 1ps

module memory_write_interface_tb;

reg PCLK;
reg PRESETn;

reg write_enable;
reg write_start;
reg [31:0] dst_addr;
reg [31:0] transfer_len;

reg m_write_ready;
wire m_write_req;
wire [31:0] m_write_addr;
wire [31:0] m_write_data;

wire fifo_read_en;
wire fifo_status;
wire [31:0] fifo_read_data;
wire write_done;

reg fifo_write_en;
reg [31:0] fifo_write_data;

reg [31:0] destination_mem [0:4095];

// Clock
initial begin
    PCLK = 1'b0;
    forever #5 PCLK = ~PCLK;
end

// FIFO
data_fifo fifo_inst (
    .PCLK(PCLK),
    .PRESETn(PRESETn),
    .write_en(fifo_write_en),
    .write_data(fifo_write_data),
    .read_en(fifo_read_en),
    .read_data(fifo_read_data),
    .fifo_status(fifo_status)
);

// Memory write interface
memory_write_interface uut (
    .PCLK(PCLK),
    .PRESETn(PRESETn),
    .write_enable(write_enable),
    .write_start(write_start),
    .dst_addr(dst_addr),
    .transfer_len(transfer_len),
    .m_write_req(m_write_req),
    .m_write_addr(m_write_addr),
    .m_write_data(m_write_data),
    .m_write_ready(m_write_ready),
    .fifo_read_en(fifo_read_en),
    .fifo_read_data(fifo_read_data),
    .fifo_status(fifo_status),
    .write_done(write_done)
);

// Simple memory-ready response
always @(negedge PCLK or negedge PRESETn) begin
    if (!PRESETn)
        m_write_ready <= 1'b0;
    else
        m_write_ready <= m_write_req;
end

// Memory accepts a write only when request and ready are high
always @(posedge PCLK) begin
    if (PRESETn && m_write_req && m_write_ready) begin
        destination_mem[m_write_addr >> 2] <= m_write_data;

        $display("WRITE: addr=%08h data=%08h",
                 m_write_addr, m_write_data);
    end
end

// Test sequence
initial begin
    PRESETn         = 1'b0;
    write_enable    = 1'b0;
    write_start     = 1'b0;
    dst_addr        = 32'h00002000;
    transfer_len    = 32'd16;
    fifo_write_en   = 1'b0;
    fifo_write_data = 32'd0;

    repeat (3) @(negedge PCLK);
    PRESETn = 1'b1;

    // Load four words into FIFO
    @(negedge PCLK);
    fifo_write_en   = 1'b1;
    fifo_write_data = 32'h11111111;

    @(negedge PCLK);
    fifo_write_data = 32'h22222222;

    @(negedge PCLK);
    fifo_write_data = 32'h33333333;

    @(negedge PCLK);
    fifo_write_data = 32'h44444444;

    @(negedge PCLK);
    fifo_write_en   = 1'b0;
    fifo_write_data = 32'd0;

    // Wait for FIFO to become full
    wait (fifo_status == 1'b1);

    // Start the transfer
    @(negedge PCLK);
    write_enable = 1'b1;
    write_start  = 1'b1;

    @(negedge PCLK);
    write_start = 1'b0;

    // Wait for completion
    wait (write_done == 1'b1);
    @(negedge PCLK);

    $display("");
    $display("----- DESTINATION MEMORY -----");
    $display("2000 = %08h", destination_mem[32'h2000 >> 2]);
    $display("2004 = %08h", destination_mem[32'h2004 >> 2]);
    $display("2008 = %08h", destination_mem[32'h2008 >> 2]);
    $display("200C = %08h", destination_mem[32'h200C >> 2]);
    $display("------------------------------");
    $display("SIMULATION COMPLETED");

    #20;
    $finish;
end

// Timeout in case the transfer never completes
initial begin
    #2000;
    $display("ERROR: Simulation timeout");
    $finish;
end

endmodule
