
`timescale 1ns / 1ps

module dma_register (
    input  wire        PCLK,
    input  wire        PRESETn,

    // Register interface from APB slave
    input  wire        reg_write,
    input  wire        reg_read,
    input  wire [11:0] reg_addr,
    input  wire [31:0] reg_wdata,
    output reg  [31:0] reg_rdata,

    // DMA configuration outputs
    output reg         dma_start,
    output reg  [1:0]  dma_mode,
    output reg         irq_enable,
    output reg  [31:0] src_addr,
    output reg  [31:0] dst_addr,
    output reg  [31:0] transfer_len
);

    // Register addresses
    localparam ADDR_CONTROL = 12'h000;
    localparam ADDR_SOURCE  = 12'h004;
    localparam ADDR_DEST    = 12'h008;
    localparam ADDR_LENGTH  = 12'h00C;

    //==================================================
    // REGISTER WRITE LOGIC
    //==================================================

    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            dma_start    <= 1'b0;
            dma_mode     <= 2'b00;
            irq_enable   <= 1'b0;
            src_addr     <= 32'd0;
            dst_addr     <= 32'd0;
            transfer_len <= 32'd0;
        end else begin

            // Start signal is a one-clock pulse
            dma_start <= 1'b0;

            if (reg_write) begin
                case (reg_addr)

                    ADDR_CONTROL: begin
                        dma_mode   <= reg_wdata[1:0];
                        dma_start  <= reg_wdata[2];
                        irq_enable <= reg_wdata[3];
                    end

                    ADDR_SOURCE: begin
                        src_addr <= reg_wdata;
                    end

                    ADDR_DEST: begin
                        dst_addr <= reg_wdata;
                    end

                    ADDR_LENGTH: begin
                        transfer_len <= reg_wdata;
                    end

                    default: begin
                        // Ignore writes to unmapped addresses
                    end

                endcase
            end
        end
    end

    //==================================================
    // REGISTER READ LOGIC
    //==================================================

    // Combinational readback ensures reg_rdata is valid
    // when the APB interface samples it.
    always @(*) begin
        case (reg_addr)

            ADDR_CONTROL: begin
                reg_rdata = {
                    28'b0,
                    irq_enable,
                    1'b0,
                    dma_mode
                };
            end

            ADDR_SOURCE: begin
                reg_rdata = src_addr;
            end

            ADDR_DEST: begin
                reg_rdata = dst_addr;
            end

            ADDR_LENGTH: begin
                reg_rdata = transfer_len;
            end

            default: begin
                reg_rdata = 32'd0;
            end

        endcase
    end

endmodule
