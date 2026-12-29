`timescale 1ns / 1ps

module apb_slave_interface (
    input              PCLK,
    input              PRESETn,

    // APB interface
    input              PSEL,
    input              PENABLE,
    input              PWRITE,
    input      [11:0]  PADDR,
    input      [31:0]  PWDATA,

    output reg [31:0]  PRDATA,
    output             PREADY,
    output             PSLVERR,

    // Register-bank interface
    output reg         reg_write,
    output reg         reg_read,
    output reg [11:0]  reg_addr,
    output reg [31:0]  reg_wdata,
    input      [31:0]  reg_rdata
);

    assign PREADY  = 1'b1;
    assign PSLVERR = 1'b0;

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            PRDATA    <= 32'd0;
            reg_write <= 1'b0;
            reg_read  <= 1'b0;
            reg_addr  <= 12'd0;
            reg_wdata <= 32'd0;
        end else begin
            reg_write <= 1'b0;
            reg_read  <= 1'b0;

            // APB setup phase: capture the address.
            if (PSEL && !PENABLE) begin
                reg_addr <= PADDR;

                if (PWRITE)
                    reg_wdata <= PWDATA;
            end

            // APB access phase.
            if (PSEL && PENABLE) begin
                if (PWRITE) begin
                    reg_write <= 1'b1;
                end else begin
                    reg_read <= 1'b1;
                    PRDATA   <= reg_rdata;
                end
            end
        end
    end

endmodule
