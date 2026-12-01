`timescale 1ns/1ps

module tb_OpticalTransceiverController;

    // Signals
    
    logic        pclk, preset_n;
    logic        psel, penable, pwrite;
    logic [3:0]  paddr;
    logic [31:0] pwdata, prdata;
    logic        pready, pslverr;

    logic        laser_enable, laser_power_good, receiver_lock;
    logic signed [7:0] temperature_c;
    logic [31:0] optical_data_in;
    logic        data_valid;

    logic [31:0] optical_data_out;
    logic        heater_enable, cooler_enable;
    logic        link_up, fault_flag;
    logic [31:0] STATUS_REG, ERROR_REG, CTRL_REG;
    logic [2:0]  state;
    logic        any_fault_dbg;

    // DUT
   
    OpticalTransceiverController dut (
        .clk              (clk),
        .rst_n            (rst_n),
        .pclk             (pclk),
        .preset_n         (preset_n),
        .psel             (psel),
        .penable          (penable),
        .pwrite           (pwrite),
        .paddr            (paddr),
        .pwdata           (pwdata),
        .prdata           (prdata),
        .pready           (pready),
        .pslverr          (pslverr),
        .laser_enable     (laser_enable),
        .laser_power_good (laser_power_good),
        .receiver_lock    (receiver_lock),
        .temperature_c    (temperature_c),
        .optical_data_in  (optical_data_in),
        .data_valid       (data_valid),
        .optical_data_out (optical_data_out),
        .heater_enable    (heater_enable),
        .cooler_enable    (cooler_enable),
        .link_up          (link_up),
        .fault_flag       (fault_flag),
        .STATUS_REG       (STATUS_REG),
        .ERROR_REG        (ERROR_REG),
        .CTRL_REG         (CTRL_REG),
        .any_fault_dbg    (any_fault_dbg),
        .state            (state)
    );
  
  // Clock & Reset

   
    initial clk = 0;
    always #5 clk = ~clk;          // 100 MHz

    assign pclk = clk;
    assign preset_n = rst_n;

    initial begin
        $dumpfile("optical_transceiver.vcd");
        $dumpvars(0, tb_OpticalTransceiverController);
    end
   // APB Helper Tasks

    task apb_write(input logic [3:0] addr, input logic [31:0] data);
        @(posedge clk);
        psel    = 1;
        pwrite  = 1;
        paddr   = addr;
        pwdata  = data;
        @(posedge clk);
        penable = 1;
        wait (pready);
        @(posedge clk);
        psel    = 0;
        penable = 0;
        pwrite  = 0;
    endtask

    task apb_read(input logic [3:0] addr, output logic [31:0] data);
        @(posedge clk);
        psel    = 1;
        pwrite  = 0;
        paddr   = addr;
        @(posedge clk);
        penable = 1;
        wait (pready);
        data = prdata;
        @(posedge clk);
        psel    = 0;
        penable = 0;
    endtask
  
  // Stimulus

    
    initial begin
        // Defaults
        rst_n            = 0;
        psel             = 0;
        penable          = 0;
        pwrite           = 0;
        paddr            = 4'h0;
        pwdata           = 32'h0;
        laser_enable     = 0;
        laser_power_good = 0;
        receiver_lock    = 0;
        temperature_c    = 25;
        optical_data_in  = 32'h0;
        data_valid       = 0;

        #25;
        rst_n = 1;
        #20;

       // 1. Normal bring-up + data transfer
      
        $display("[%0t] Starting normal bring-up", $time);
        laser_enable     = 1;
        #20;
        laser_power_good = 1;
        #30;
        receiver_lock    = 1;
        #40;

        repeat (3) begin
            @(posedge clk);
            data_valid      = 1;
            optical_data_in = $urandom();
            @(posedge clk);
            data_valid = 0;
            #15;
        end
       // 2. Temperature fault (hard fault)

       
        $display("[%0t] Injecting temperature fault", $time);
        temperature_c = 85;
        #50; // Should be in FAULT_STATE

        // 3. Clear temperature, attempt recovery WITHOUT software clear
        $display("[%0t] Clearing temperature fault - should STAY in FAULT_STATE", $time);
        temperature_c = 30;
        #50; // Will remain stuck because CTRL_REG[0] is 0

       
        // 4. Software clear to recover
      
        $display("[%0t] Writing to CTRL_REG (0x8) to clear fault and recover", $time);
        apb_write(4'h8, 32'h1); // Set fault_clear bit
        #50; // Should transition: FAULT_STATE -> LASER_STARTUP -> LINK_TRAINING -> DATA_TRANSFER

       
        // 5. Laser power fault
       
        $display("[%0t] Injecting laser power fault", $time);
        laser_power_good = 0;
        #50;

        // 6. Recovery again
        
      
        $display("[%0t] Restoring laser power and clearing fault via APB", $time);
        laser_power_good = 1;
        apb_write(4'h8, 32'h1);
        #50;

        // 7. Receiver lock loss while in DATA_TRANSFER
       
      
        $display("[%0t] Losing receiver lock", $time);
        receiver_lock = 0;
        #50;

        
        // 8. Final recovery
      
      
        $display("[%0t] Restoring receiver lock and clearing fault via APB", $time);
        receiver_lock = 1;
        apb_write(4'h8, 32'h1);
        #100;

        $display("[%0t] Test finished successfully", $time);
        $finish;
    end

    
    // Assertions
   
    property p_no_link_in_fault;
        @(posedge clk) disable iff (!rst_n)
            (state == 3'd4) |-> !link_up;
    endproperty
    assert property (p_no_link_in_fault) else $error("link_up is high while in FAULT_STATE");

    property p_fault_flag_in_fault;
        @(posedge clk) disable iff (!rst_n)
            (state == 3'd4) |-> fault_flag;
    endproperty
    assert property (p_fault_flag_in_fault) else $error("fault_flag not set in FAULT_STATE");

    property p_temp_causes_fault;
        @(posedge clk) disable iff (!rst_n)
            (temperature_c > 70) |-> ##[1:5] (state == 3'd4);
    endproperty
    assert property (p_temp_causes_fault) else $error("Temperature fault did not force FAULT_STATE");

    property p_data_stable;
        @(posedge clk) disable iff (!rst_n)
            !data_valid |-> $stable(optical_data_out);
    endproperty
    assert property (p_data_stable) else $error("optical_data_out changed without data_valid");

    // Critical: Verify software clear is required for recovery
    property p_recovery;
        @(posedge clk) disable iff (!rst_n)
            (state == 3'd4 && !dut.any_fault_dbg && dut.ctrl_reg[0]) |-> ##[1:5] (state != 3'd4);
    endproperty
    assert property (p_recovery) else $error("Failed to recover from FAULT_STATE after software clear");

    property p_cooler;
        @(posedge clk) disable iff (!rst_n)
            (temperature_c > 70) |-> cooler_enable;
    endproperty
    assert property (p_cooler);

    covergroup cg_states @(posedge clk);
        coverpoint state {
            bins idle          = {0};
            bins laser_startup = {1};
            bins link_training = {2};
            bins data_transfer = {3};
            bins fault         = {4};
        }
    endgroup
    cg_states cg_inst = new();

endmodule