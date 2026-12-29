`timescale 1ns / 1ps

module dma_top (
    input  wire        PCLK,
    input  wire        PRESETn,

    // APB configuration interface
    input  wire        PSEL,
    input  wire        PENABLE,
    input  wire        PWRITE,
    input  wire [11:0] PADDR,
    input  wire [31:0] PWDATA,
    output wire [31:0] PRDATA,
    output wire        PREADY,
    output wire        PSLVERR,

    // DMA mode and direction controls
    input  wire [1:0]  dma_direction,
    input  wire        dma_request,
    input  wire        cpu_bus_idle,

    // Source memory read interface
    output wire        m_read_req,
    output wire [31:0] m_read_addr,
    input  wire [31:0] m_read_data,
    input  wire        m_read_valid,

    // Destination memory write interface
    output wire        m_write_req,
    output wire [31:0] m_write_addr,
    output wire [31:0] m_write_data,
    input  wire        m_write_ready,

    // Peripheral write interface
    output wire        peripheral_write_req,
    output wire [31:0] peripheral_write_addr,
    output wire [31:0] peripheral_write_data,
    input  wire        peripheral_ready,

    // Interrupt control
    input  wire        irq_clear,
    output wire        DMA_IRQ,

    // DMA status
    output wire        dma_busy,
    output wire        dma_done,
    output wire        dma_error
);

    // ==================================================
    // 1. APB REGISTER INTERFACE SIGNALS
    // ==================================================

    wire        reg_write;
    wire        reg_read;
    wire [11:0] reg_addr;
    wire [31:0] reg_wdata;
    wire [31:0] reg_rdata;

    // ==================================================
    // 2. APB SLAVE INTERFACE
    // ==================================================

    apb_slave_interface u_apb_slave_interface (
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

    // ==================================================
    // 3. DMA CONFIGURATION REGISTERS
    // ==================================================

    wire        dma_start;
    wire [1:0]  dma_mode;
    wire        irq_enable;
    wire [31:0] src_addr;
    wire [31:0] dst_addr;
    wire [31:0] transfer_len;

    dma_register u_dma_register (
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

    // ==================================================
    // 4. SHARED 4 x 32-BIT FIFO
    // ==================================================

    wire        fifo_write_en;
    wire [31:0] fifo_write_data;
    wire        fifo_read_en;
    wire [31:0] fifo_read_data;
    wire        fifo_status;

    data_fifo u_data_fifo (
        .PCLK(PCLK),
        .PRESETn(PRESETn),

        .write_en(fifo_write_en),
        .write_data(fifo_write_data),

        .read_en(fifo_read_en),
        .read_data(fifo_read_data),

        .fifo_status(fifo_status)
    );

    // ==================================================
    // 5. MAIN DMA FSM
    // ==================================================

    wire        p_write_req;
    wire [31:0] p_write_addr;
    wire [31:0] p_write_data;
    wire        p_write_ready;

    dma_fsm u_dma_fsm (
        .PCLK(PCLK),
        .PRESETn(PRESETn),

        .dma_start(dma_start),
        .dma_mode(dma_mode),
        .dma_request(dma_request),
        .cpu_bus_idle(cpu_bus_idle),
        .dma_direction(dma_direction),

        .src_addr(src_addr),
        .dst_addr(dst_addr),
        .transfer_len(transfer_len),

        .m_read_req(m_read_req),
        .m_read_addr(m_read_addr),
        .m_read_data(m_read_data),
        .m_read_valid(m_read_valid),

        .m_write_req(m_write_req),
        .m_write_addr(m_write_addr),
        .m_write_data(m_write_data),
        .m_write_ready(m_write_ready),

        .p_write_req(p_write_req),
        .p_write_addr(p_write_addr),
        .p_write_data(p_write_data),
        .p_write_ready(p_write_ready),

        .fifo_write_en(fifo_write_en),
        .fifo_write_data(fifo_write_data),
        .fifo_read_en(fifo_read_en),
        .fifo_read_data(fifo_read_data),
        .fifo_status(fifo_status),

        .dma_busy(dma_busy),
        .dma_done(dma_done),
        .dma_error(dma_error)
    );

    // ==================================================
    // 6. PERIPHERAL WRITE INTERFACE
    // Corrected: PCLK and PRESETn are connected.
    // ==================================================

    peripheral_write_interface u_peripheral_write (
        .clk(PCLK),
        .reset_n(PRESETn),

        .p_write_req(p_write_req),
        .p_write_addr(p_write_addr),
        .p_write_data(p_write_data),

        .peripheral_ready(peripheral_ready),

        .peripheral_write_req(peripheral_write_req),
        .peripheral_write_addr(peripheral_write_addr),
        .peripheral_write_data(peripheral_write_data),

        .p_write_ready(p_write_ready)
    );

    // ==================================================
    // 7. INTERRUPT GENERATION
    // ==================================================

    interrupt_generation u_interrupt_generation (
        .PCLK(PCLK),
        .PRESETn(PRESETn),

        .dma_done(dma_done),
        .dma_error(dma_error),

        .irq_enable(irq_enable),
        .irq_clear(irq_clear),

        .DMA_IRQ(DMA_IRQ)
    );

    // ==================================================
    // 8. MEMORY READ INTERFACE
    // Display-only instance; not connected to DMA path.
    // ==================================================

    (* KEEP_HIERARCHY = "yes", DONT_TOUCH = "yes" *)
    memory_read_interface u_memory_read_interface (
        .PCLK(PCLK),
        .PRESETn(PRESETn),

        .read_enable(1'b0),
        .read_start(1'b0),
        .src_addr(32'h00001000),
        .transfer_len(32'h00000010),

        .m_read_req(),
        .m_read_addr(),
        .m_read_data(32'b0),
        .m_read_valid(1'b0),

        .fifo_write_en(),
        .fifo_write_data(),
        .fifo_status(1'b0),

        .read_done()
    );

    // ==================================================
    // 9. MEMORY WRITE INTERFACE
    // Display-only instance; not connected to DMA path.
    // ==================================================

    (* KEEP_HIERARCHY = "yes", DONT_TOUCH = "yes" *)
    memory_write_interface u_memory_write_interface (
        .PCLK(PCLK),
        .PRESETn(PRESETn),

        .write_enable(1'b0),
        .write_start(1'b0),

        .dst_addr(32'h00002000),
        .transfer_len(32'h00000010),

        .m_write_req(),
        .m_write_addr(),
        .m_write_data(),

        .m_write_ready(1'b0),

        .fifo_read_en(),
        .fifo_read_data(32'b0),
        .fifo_status(1'b0),

        .write_done()
    );

endmodule
