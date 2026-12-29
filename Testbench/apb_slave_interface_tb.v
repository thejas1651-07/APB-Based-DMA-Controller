`timescale 1ns / 1ps

module apb_slave_interface_tb;

    reg PCLK;
    reg PRESETn;

    reg PSEL;
    reg PENABLE;
    reg PWRITE;
    reg [11:0] PADDR;
    reg [31:0] PWDATA;

    wire [31:0] PRDATA;
    wire PREADY;
    wire PSLVERR;

    wire reg_write;
    wire reg_read;
    wire [11:0] reg_addr;
    wire [31:0] reg_wdata;
    reg [31:0] reg_rdata;

    reg [31:0] control_reg;
    reg [31:0] source_reg;
    reg [31:0] destination_reg;
    reg [31:0] length_reg;

    // APB slave interface
    apb_slave_interface uut (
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

    // Clock: 10 ns period
    initial begin
        PCLK = 0;
        forever #5 PCLK = ~PCLK;
    end

    // Simple register model
    always @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            control_reg     <= 32'b0;
            source_reg      <= 32'b0;
            destination_reg <= 32'b0;
            length_reg      <= 32'b0;
        end
        else if (reg_write) begin
            case (reg_addr)
                12'h000: control_reg     <= reg_wdata;
                12'h004: source_reg      <= reg_wdata;
                12'h008: destination_reg <= reg_wdata;
                12'h00C: length_reg      <= reg_wdata;
                default: ;
            endcase
        end
    end

    // Combinational read data
    always @(*) begin
        case (reg_addr)
            12'h000: reg_rdata = control_reg;
            12'h004: reg_rdata = source_reg;
            12'h008: reg_rdata = destination_reg;
            12'h00C: reg_rdata = length_reg;
            default: reg_rdata = 32'b0;
        endcase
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

            // Complete access
            @(negedge PCLK);
            PSEL    = 1'b0;
            PENABLE = 1'b0;
            PWRITE  = 1'b0;
            PADDR   = 12'b0;
            PWDATA  = 32'b0;

            // Allow registered write pulse to be consumed
            repeat (2) @(negedge PCLK);

            $display("[%0t] APB WRITE: Address = %03h, Data = %08h",
                     $time, addr, data);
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

            // Allow PRDATA to update
            @(posedge PCLK);
            #1;
            read_value = PRDATA;

            $display("[%0t] APB READ : Address = %03h, Data = %08h",
                     $time, addr, read_value);

            @(negedge PCLK);
            PSEL    = 1'b0;
            PENABLE = 1'b0;
            PADDR   = 12'b0;
        end
    endtask

    // Test sequence
    initial begin
        PSEL    = 0;
        PENABLE = 0;
        PWRITE  = 0;
        PADDR   = 0;
        PWDATA  = 0;

        PRESETn = 0;

        $display("-----------------------------------------");
        $display(" APB SLAVE INTERFACE TEST");
        $display("-----------------------------------------");

        repeat (3) @(negedge PCLK);
        PRESETn = 1;

        // Write test
        apb_write(12'h004, 32'h00001000);
        apb_write(12'h008, 32'h00002000);
        apb_write(12'h00C, 32'h00000010);
        apb_write(12'h000, 32'h0000000D);

        // Readback test
        apb_read(12'h004);
        apb_read(12'h008);
        apb_read(12'h00C);
        apb_read(12'h000);

        $display("-----------------------------------------");
        $display(" APB SLAVE INTERFACE TEST COMPLETED");
        $display("-----------------------------------------");

        #20;
        $finish;
    end

    // Monitor APB status
    initial begin
        $monitor(
            "Time=%0t PSEL=%b PENABLE=%b PWRITE=%b PADDR=%03h PREADY=%b PSLVERR=%b",
            $time, PSEL, PENABLE, PWRITE, PADDR, PREADY, PSLVERR
        );
    end

endmodule
