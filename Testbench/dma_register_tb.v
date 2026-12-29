`timescale 1ns / 1ps

module dma_register_tb;

    reg PCLK;
    reg PRESETn;

    // APB master signals
    reg PSEL;
    reg PENABLE;
    reg PWRITE;
    reg [11:0] PADDR;
    reg [31:0] PWDATA;

    // APB read/status signals
    wire [31:0] PRDATA;
    wire PREADY;
    wire PSLVERR;

    // Internal register interface
    wire reg_write;
    wire reg_read;
    wire [11:0] reg_addr;
    wire [31:0] reg_wdata;
    wire [31:0] reg_rdata;

    // DMA configuration outputs
    wire dma_start;
    wire [1:0] dma_mode;
    wire irq_enable;
    wire [31:0] src_addr;
    wire [31:0] dst_addr;
    wire [31:0] transfer_len;

    // APB slave interface
    apb_slave_interface apb_inst (
        .PCLK(PCLK),
        .PRESETn(PRESETn),

        .PSEL(PSEL),
        .PENABLE(PENABLE),
        .PWRITE(PWRITE),
        .PADDR(PADDR),
        .PWDATA(PWDATA),

        .PRDATA(PRDATA),
        .PREADY(PREADY),
        .PSLVERR(PSLVERR),

        .reg_write(reg_write),
        .reg_read(reg_read),
        .reg_addr(reg_addr),
        .reg_wdata(reg_wdata),
        .reg_rdata(reg_rdata)
    );

    // DMA register bank
    dma_register dma_reg_inst (
        .PCLK(PCLK),
        .PRESETn(PRESETn),

        .reg_write(reg_write),
        .reg_read(reg_read),
        .reg_addr(reg_addr),
        .reg_wdata(reg_wdata),
        .reg_rdata(reg_rdata),

        .dma_start(dma_start),
        .dma_mode(dma_mode),
        .irq_enable(irq_enable),
        .src_addr(src_addr),
        .dst_addr(dst_addr),
        .transfer_len(transfer_len)
    );

    // Clock generation: 10 ns period
    initial begin
        PCLK = 0;
        forever #5 PCLK = ~PCLK;
    end

    // APB write task
    task apb_write;
        input [11:0] addr;
        input [31:0] data;
        begin
            // Setup phase
            @(negedge PCLK);
            PSEL    = 1'b1;
            PENABLE = 1'b0;
            PWRITE  = 1'b1;
            PADDR   = addr;
            PWDATA  = data;

            // Access phase
            @(negedge PCLK);
            PENABLE = 1'b1;

            // Complete the access
            @(negedge PCLK);
            PSEL    = 1'b0;
            PENABLE = 1'b0;
            PWRITE  = 1'b0;
            PADDR   = 12'b0;
            PWDATA  = 32'b0;

            // Allow register write to complete
            repeat (2) @(negedge PCLK);

            $display(
                "[%0t] WRITE addr=%03h data=%08h",
                $time, addr, data
            );
        end
    endtask

    // APB read task
    task apb_read;
        input [11:0] addr;
        reg [31:0] read_value;
        begin
            // Setup phase
            @(negedge PCLK);
            PSEL    = 1'b1;
            PENABLE = 1'b0;
            PWRITE  = 1'b0;
            PADDR   = addr;
            PWDATA  = 32'b0;

            // Access phase
            @(negedge PCLK);
            PENABLE = 1'b1;

            // Capture read data
            @(posedge PCLK);
            #1;
            read_value = PRDATA;

            $display(
                "[%0t] READ  addr=%03h data=%08h",
                $time, addr, read_value
            );

            @(negedge PCLK);
            PSEL    = 1'b0;
            PENABLE = 1'b0;
            PADDR   = 12'b0;
        end
    endtask

    // Main test sequence
    initial begin
        PSEL    = 0;
        PENABLE = 0;
        PWRITE  = 0;
        PADDR   = 0;
        PWDATA  = 0;
        PRESETn = 0;

        $display("=========================================");
        $display(" DMA REGISTER TESTBENCH");
        $display("=========================================");

        // Reset
        repeat (3) @(negedge PCLK);
        PRESETn = 1;

        // Configure source, destination and length
        apb_write(12'h004, 32'h00001000);
        apb_write(12'h008, 32'h00002000);
        apb_write(12'h00C, 32'h00000010);

        // Burst mode, start=1, irq_enable=1
        apb_write(12'h000, 32'h0000000C);

        // Check stored register outputs
        $display("");
        $display("----- DMA REGISTER OUTPUTS -----");
        $display("Source Address      = %08h", src_addr);
        $display("Destination Address = %08h", dst_addr);
        $display("Transfer Length     = %08h", transfer_len);
        $display("DMA Mode            = %02b", dma_mode);
        $display("IRQ Enable          = %b", irq_enable);
        $display("DMA Start           = %b", dma_start);

        // Read the programmed registers through APB
        $display("");
        $display("----- APB READBACK -----");

        apb_read(12'h004);
        apb_read(12'h008);
        apb_read(12'h00C);
        apb_read(12'h000);

        // Check another mode: Cycle Steal
        // Mode = 01, start = 1, IRQ enable = 1
        apb_write(12'h000, 32'h0000000D);

        $display("");
        $display("----- UPDATED CONTROL -----");
        $display("DMA Mode            = %02b", dma_mode);
        $display("IRQ Enable          = %b", irq_enable);

        $display("=========================================");
        $display(" DMA REGISTER TEST COMPLETED");
        $display("=========================================");

        #20;
        $finish;
    end

    // Monitor key signals
    initial begin
        $monitor(
            "Time=%0t | reg_write=%b reg_read=%b reg_addr=%03h | dma_start=%b mode=%02b",
            $time, reg_write, reg_read, reg_addr,
            dma_start, dma_mode
        );
    end

endmodule
