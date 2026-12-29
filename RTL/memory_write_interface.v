`timescale 1ns / 1ps

module memory_write_interface (
    input              PCLK,
    input              PRESETn,

    input              write_enable,
    input              write_start,

    input      [31:0]  dst_addr,
    input      [31:0]  transfer_len,

    output reg         m_write_req,
    output reg [31:0]  m_write_addr,
    output reg [31:0]  m_write_data,

    input              m_write_ready,

    output reg         fifo_read_en,
    input      [31:0]  fifo_read_data,
    input              fifo_status,

    output reg         write_done
);

    localparam ST_IDLE  = 3'd0;
    localparam ST_READ  = 3'd1;
    localparam ST_WAIT  = 3'd2;
    localparam ST_SETUP = 3'd3;
    localparam ST_WRITE = 3'd4;

    reg [2:0] state;
    reg [31:0] current_dst_addr;
    reg [31:0] write_count;
    reg [31:0] total_words;

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            state            <= ST_IDLE;
            current_dst_addr <= 32'd0;
            write_count      <= 32'd0;
            total_words      <= 32'd0;
            m_write_req      <= 1'b0;
            m_write_addr     <= 32'd0;
            m_write_data     <= 32'd0;
            fifo_read_en     <= 1'b0;
            write_done       <= 1'b0;
        end
        else begin
            fifo_read_en <= 1'b0;
            write_done   <= 1'b0;

            case (state)

                ST_IDLE: begin
                    m_write_req <= 1'b0;

                    // fifo_status means FIFO FULL
                    if (write_start && write_enable &&
                        fifo_status &&
                        (transfer_len != 0) &&
                        (transfer_len[1:0] == 2'b00)) begin

                        current_dst_addr <= dst_addr;
                        write_count      <= 32'd0;
                        total_words      <= transfer_len >> 2;
                        state            <= ST_READ;
                    end
                end

                ST_READ: begin
                    fifo_read_en <= 1'b1;
                    state        <= ST_WAIT;
                end

                // FIFO accepts the previous read_en at this edge.
                // Its registered read_data updates after the edge.
                ST_WAIT: begin
                    state <= ST_SETUP;
                end

                // Capture the now-valid FIFO data.
                ST_SETUP: begin
                    m_write_addr <= current_dst_addr;
                    m_write_data <= fifo_read_data;
                    m_write_req  <= 1'b1;
                    state        <= ST_WRITE;
                end

                // Hold request, address and data until accepted.
                ST_WRITE: begin
                    if (m_write_ready) begin
                        m_write_req <= 1'b0;

                        if (write_count == total_words - 1'b1) begin
                            write_done <= 1'b1;
                            state      <= ST_IDLE;
                        end
                        else begin
                            write_count      <= write_count + 1'b1;
                            current_dst_addr <= current_dst_addr + 32'd4;
                            state            <= ST_READ;
                        end
                    end
                end

                default: begin
                    state        <= ST_IDLE;
                    m_write_req  <= 1'b0;
                    fifo_read_en <= 1'b0;
                end

            endcase
        end
    end

endmodule
