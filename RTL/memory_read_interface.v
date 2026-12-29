`timescale 1ns / 1ps

module memory_read_interface (
    input              PCLK,
    input              PRESETn,

    input              read_enable,
    input              read_start,
    input      [31:0]  src_addr,
    input      [31:0]  transfer_len,

    output reg         m_read_req,
    output reg [31:0]  m_read_addr,
    input      [31:0]  m_read_data,
    input              m_read_valid,

    output reg         fifo_write_en,
    output reg [31:0]  fifo_write_data,
    input              fifo_status,

    output reg         read_done
);

    localparam IDLE       = 3'd0;
    localparam ISSUE_READ = 3'd1;
    localparam WAIT_DATA  = 3'd2;
    localparam SEND_FIFO  = 3'd3;
    localparam FIFO_WRITE = 3'd4;

    reg [2:0] state;
    reg [31:0] current_addr;
    reg [31:0] words_remaining;
    reg [31:0] pending_data;

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            state           <= IDLE;
            current_addr    <= 32'd0;
            words_remaining <= 32'd0;
            pending_data    <= 32'd0;
            m_read_req      <= 1'b0;
            m_read_addr     <= 32'd0;
            fifo_write_en   <= 1'b0;
            fifo_write_data <= 32'd0;
            read_done       <= 1'b0;
        end
        else begin
            fifo_write_en <= 1'b0;
            read_done     <= 1'b0;

            case (state)

                IDLE: begin
                    m_read_req <= 1'b0;

                    if (read_start && read_enable &&
                        (transfer_len != 0) &&
                        (transfer_len[1:0] == 2'b00)) begin

                        current_addr    <= src_addr;
                        m_read_addr     <= src_addr;
                        words_remaining <= transfer_len >> 2;
                        state           <= ISSUE_READ;
                    end
                end

                ISSUE_READ: begin
                    m_read_req <= 1'b1;
                    state      <= WAIT_DATA;
                end

                WAIT_DATA: begin
                    if (m_read_valid) begin
                        m_read_req   <= 1'b0;
                        pending_data <= m_read_data;
                        state        <= SEND_FIFO;
                    end
                end

                SEND_FIFO: begin
                    m_read_req <= 1'b0;

                    // fifo_status = 1 means FULL
                    if (!fifo_status) begin
                        fifo_write_data <= pending_data;
                        fifo_write_en   <= 1'b1;
                        state           <= FIFO_WRITE;
                    end
                end

                FIFO_WRITE: begin
                    // FIFO accepts the asserted write enable
                    // on this rising edge.
                    if (words_remaining == 32'd1) begin
                        words_remaining <= 32'd0;
                        read_done       <= 1'b1;
                        state           <= IDLE;
                    end
                    else begin
                        words_remaining <= words_remaining - 1'b1;
                        current_addr    <= current_addr + 32'd4;
                        m_read_addr     <= current_addr + 32'd4;
                        state           <= ISSUE_READ;
                    end
                end

                default: begin
                    state         <= IDLE;
                    m_read_req    <= 1'b0;
                    fifo_write_en <= 1'b0;
                end

            endcase
        end
    end

endmodule
