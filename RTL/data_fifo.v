
`timescale 1ns / 1ps

module data_fifo (
    input  wire        PCLK,
    input  wire        PRESETn,

    input  wire        write_en,
    input  wire [31:0] write_data,

    input  wire        read_en,
    output reg  [31:0] read_data,

    output wire        fifo_status
);

    reg [31:0] mem [0:3];

    reg [1:0] write_ptr;
    reg [1:0] read_ptr;
    reg [2:0] count;

    wire fifo_full;
    wire fifo_empty;
    wire do_write;
    wire do_read;

    assign fifo_full  = (count == 3'd4);
    assign fifo_empty = (count == 3'd0);

    // fifo_status indicates FULL
    assign fifo_status = fifo_full;

    assign do_write = write_en && !fifo_full;
    assign do_read  = read_en && !fifo_empty;

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            write_ptr <= 2'd0;
            read_ptr  <= 2'd0;
            count     <= 3'd0;
            read_data <= 32'd0;
        end
        else begin

            // Write data into FIFO
            if (do_write) begin
                mem[write_ptr] <= write_data;
                write_ptr <= write_ptr + 1'b1;
            end

            // Read data from FIFO
            if (do_read) begin
                read_data <= mem[read_ptr];
                read_ptr <= read_ptr + 1'b1;
            end

            // Update FIFO count
            case ({do_write, do_read})
                2'b10: count <= count + 1'b1;
                2'b01: count <= count - 1'b1;
                2'b11: count <= count;
                default: count <= count;
            endcase
        end
    end

endmodule
