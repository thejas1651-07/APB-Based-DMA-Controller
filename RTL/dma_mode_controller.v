
`timescale 1ns / 1ps

module dma_mode_controller (

    input  wire       PCLK,
    input  wire       PRESETn,

    // DMA control
    input  wire       dma_start,
    input  wire [1:0] dma_mode,

    // External conditions
    input  wire       dma_request,
    input  wire       cpu_bus_idle,

    // Transfer completion
    input  wire       transfer_done,

    // Status
    output reg        dma_busy,

    // Mode enables
    output reg        mode_enable,
    output reg        burst_active,
    output reg        cycle_steal_active,
    output reg        demand_active,
    output reg        transparent_active
);

    // Mode definitions
    localparam BURST       = 2'b00;
    localparam CYCLE_STEAL = 2'b01;
    localparam DEMAND      = 2'b10;
    localparam TRANSPARENT = 2'b11;

    // Internal registers
    reg [1:0] current_mode;
    reg       cycle_toggle;

    // DMA mode controller
    always @(posedge PCLK or negedge PRESETn) begin

        if (!PRESETn) begin

            dma_busy           <= 1'b0;

            mode_enable        <= 1'b0;
            burst_active       <= 1'b0;
            cycle_steal_active <= 1'b0;
            demand_active      <= 1'b0;
            transparent_active <= 1'b0;

            current_mode       <= BURST;
            cycle_toggle       <= 1'b0;

        end else begin

            // Default outputs
            mode_enable        <= 1'b0;
            burst_active       <= 1'b0;
            cycle_steal_active <= 1'b0;
            demand_active      <= 1'b0;
            transparent_active <= 1'b0;

            // Start a new DMA transfer
            if (dma_start && !dma_busy) begin

                dma_busy     <= 1'b1;
                current_mode <= dma_mode;
                cycle_toggle <= 1'b0;

            end

            // Complete the DMA transfer
            if (dma_busy && transfer_done) begin

                dma_busy     <= 1'b0;
                cycle_toggle <= 1'b0;

            end

            // Operate the selected mode
            if (dma_busy && !transfer_done) begin

                case (current_mode)

                    // Burst mode
                    BURST: begin

                        mode_enable  <= 1'b1;
                        burst_active <= 1'b1;

                    end

                    // Cycle-steal mode
                    CYCLE_STEAL: begin

                        cycle_toggle <= ~cycle_toggle;

                        if (cycle_toggle) begin

                            mode_enable        <= 1'b1;
                            cycle_steal_active <= 1'b1;

                        end

                    end

                    // Demand mode
                    DEMAND: begin

                        if (dma_request) begin

                            mode_enable   <= 1'b1;
                            demand_active <= 1'b1;

                        end

                    end

                    // Transparent mode
                    TRANSPARENT: begin

                        if (cpu_bus_idle) begin

                            mode_enable        <= 1'b1;
                            transparent_active <= 1'b1;

                        end

                    end

                    default: begin

                        mode_enable <= 1'b0;

                    end

                endcase

            end

        end

    end

endmodule
