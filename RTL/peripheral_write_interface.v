`timescale 1ns / 1ps

(* KEEP_HIERARCHY = "yes" *)
module peripheral_write_interface (

    input  wire        clk,
    input  wire        reset_n,

    input  wire        p_write_req,
    input  wire [31:0] p_write_addr,
    input  wire [31:0] p_write_data,

    input  wire        peripheral_ready,

    output wire        peripheral_write_req,
    output wire [31:0] peripheral_write_addr,
    output wire [31:0] peripheral_write_data,

    output wire        p_write_ready
);

    localparam [31:0] PERIPHERAL_ADDR = 32'h00003000;

    reg        write_req_reg;
    reg [31:0] write_data_reg;

    // The input can be accepted if the output register is
    // empty, or if the current transfer is being accepted.
    assign p_write_ready =
           (~write_req_reg) | peripheral_ready;

    // Registered peripheral outputs.
    assign peripheral_write_req  = write_req_reg;
    assign peripheral_write_data = write_data_reg;
    assign peripheral_write_addr = PERIPHERAL_ADDR;

    // One-entry registered output buffer.
    always @(posedge clk or negedge reset_n) begin
        if (!reset_n) begin
            write_req_reg  <= 1'b0;
            write_data_reg <= 32'b0;
        end
        else if (p_write_ready) begin
            write_req_reg <= p_write_req;

            if (p_write_req)
                write_data_reg <= p_write_data;
        end
    end

endmodule
