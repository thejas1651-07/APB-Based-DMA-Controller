
`timescale 1ns / 1ps

module dma_fsm (
    input wire PCLK,
    input wire PRESETn,

    input wire dma_start,
    input wire [1:0] dma_mode,
    input wire dma_request,
    input wire cpu_bus_idle,
    input wire [1:0] dma_direction,

    input wire [31:0] src_addr,
    input wire [31:0] dst_addr,
    input wire [31:0] transfer_len,

    output reg m_read_req,
    output reg [31:0] m_read_addr,
    input wire [31:0] m_read_data,
    input wire m_read_valid,

    output reg m_write_req,
    output reg [31:0] m_write_addr,
    output reg [31:0] m_write_data,
    input wire m_write_ready,

    output reg p_write_req,
    output reg [31:0] p_write_addr,
    output reg [31:0] p_write_data,
    input wire p_write_ready,

    output reg fifo_write_en,
    output reg [31:0] fifo_write_data,
    output reg fifo_read_en,
    input wire [31:0] fifo_read_data,
    input wire fifo_status,

    output wire dma_busy,
    output wire dma_done,
    output wire dma_error
);

    localparam IDLE       = 4'd0;
    localparam MEM_REQ    = 4'd1;
    localparam MEM_WAIT   = 4'd2;
    localparam FIFO_READ  = 4'd3;
    localparam FIFO_WAIT  = 4'd4;
    localparam FIFO_LATCH = 4'd5;
    localparam DEST_WRITE = 4'd6;
    localparam DONE       = 4'd7;
    localparam ERROR      = 4'd8;

    reg [3:0] state;
    reg start_seen;

    reg [31:0] current_src_addr;
    reg [31:0] current_dst_addr;
    reg [31:0] total_words;
    reg [31:0] current_word;
    reg [31:0] fifo_data_reg;

    reg transfer_allowed;

    // DMA modes:
    // 00 = Burst
    // 01 = Cycle Steal
    // 10 = Demand
    // 11 = Transparent
    always @(*) begin
        case (dma_mode)
            2'b00: transfer_allowed = 1'b1;
            2'b01: transfer_allowed = 1'b1;
            2'b10: transfer_allowed = dma_request;
            2'b11: transfer_allowed = cpu_bus_idle;
            default: transfer_allowed = 1'b0;
        endcase
    end

    assign dma_busy =
        (state != IDLE) &&
        (state != DONE) &&
        (state != ERROR);

    assign dma_done  = (state == DONE);
    assign dma_error = (state == ERROR);

    // ------------------------------------------------
    // Output logic
    //
    // M2M: memory destination signals are selected.
    // M2P: peripheral destination signals are selected.
    // The inactive destination path remains zero.
    // Selected address/data remain visible between writes.
    // ------------------------------------------------
    always @(*) begin
        m_read_req      = 1'b0;
        m_read_addr     = current_src_addr;

        m_write_req     = 1'b0;
        m_write_addr    = 32'b0;
        m_write_data    = 32'b0;

        p_write_req     = 1'b0;
        p_write_addr    = 32'b0;
        p_write_data    = 32'b0;

        fifo_write_en   = 1'b0;
        fifo_write_data = m_read_data;
        fifo_read_en    = 1'b0;

        // Select the destination path.
        // Do not clear its address/data between words.
        if (dma_direction == 2'b00) begin
            m_write_addr = current_dst_addr;
            m_write_data = fifo_data_reg;
        end
        else if (dma_direction == 2'b01) begin
            p_write_addr = dst_addr;
            p_write_data = fifo_data_reg;
        end

        case (state)

            MEM_REQ: begin
                if (transfer_allowed &&
                    !fifo_status &&
                    (dma_direction == 2'b00 ||
                     dma_direction == 2'b01)) begin
                    m_read_req = 1'b1;
                end
            end

            MEM_WAIT: begin
                if (m_read_valid && !fifo_status) begin
                    fifo_write_en   = 1'b1;
                    fifo_write_data = m_read_data;
                end
            end

            FIFO_READ: begin
                if (transfer_allowed)
                    fifo_read_en = 1'b1;
            end

            DEST_WRITE: begin
                if (transfer_allowed) begin
                    if (dma_direction == 2'b00)
                        m_write_req = 1'b1;
                    else if (dma_direction == 2'b01)
                        p_write_req = 1'b1;
                end
            end

            default: begin
            end

        endcase
    end

    // ------------------------------------------------
    // Sequential FSM
    // ------------------------------------------------
    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            state            <= IDLE;
            start_seen       <= 1'b0;
            current_src_addr <= 32'b0;
            current_dst_addr <= 32'b0;
            total_words      <= 32'b0;
            current_word     <= 32'b0;
            fifo_data_reg    <= 32'b0;
        end
        else begin

            if (!dma_start)
                start_seen <= 1'b0;

            case (state)

                IDLE: begin
                    if (dma_start && !start_seen) begin
                        start_seen <= 1'b1;

                        if ((dma_direction == 2'b00 ||
                             dma_direction == 2'b01) &&
                            transfer_len != 0 &&
                            transfer_len[1:0] == 2'b00) begin

                            current_src_addr <= src_addr;
                            current_dst_addr <= dst_addr;
                            total_words      <= transfer_len >> 2;
                            current_word     <= 32'd0;
                            

                            state <= MEM_REQ;
                        end
                        else begin
                            state <= ERROR;
                        end
                    end
                end

                MEM_REQ: begin
                    if (transfer_allowed &&
                        !fifo_status &&
                        (dma_direction == 2'b00 ||
                         dma_direction == 2'b01)) begin
                        state <= MEM_WAIT;
                    end
                end

                MEM_WAIT: begin
                    if (m_read_valid && !fifo_status)
                        state <= FIFO_READ;
                end

                FIFO_READ: begin
                    if (transfer_allowed)
                        state <= FIFO_WAIT;
                end

                FIFO_WAIT: begin
                    state <= FIFO_LATCH;
                end

                FIFO_LATCH: begin
                    fifo_data_reg <= fifo_read_data;
                    state <= DEST_WRITE;
                end

                DEST_WRITE: begin
                    if (transfer_allowed) begin
                        if ((dma_direction == 2'b00 &&
                             m_write_ready) ||
                            (dma_direction == 2'b01 &&
                             p_write_ready)) begin

                            if (current_word == total_words - 1'b1) begin
                                state <= DONE;
                            end
                            else begin
                                current_src_addr <=
                                    current_src_addr + 32'd4;

                                if (dma_direction == 2'b00) begin
                                    current_dst_addr <=
                                        current_dst_addr + 32'd4;
                                end
                                else begin
                                    current_dst_addr <= dst_addr;
                                end

                                current_word <= current_word + 1'b1;
                                state <= MEM_REQ;
                            end
                        end
                    end
                end

                DONE: begin
                    state <= IDLE;
                end

                ERROR: begin
                    state <= IDLE;
                end

                default: begin
                    state <= IDLE;
                end

            endcase
        end
    end

endmodule
