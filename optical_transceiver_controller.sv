`timescale 1ns/1ps

module OpticalTransceiverController (
    input  logic        clk,
    input  logic        rst_n,

    // APB Interface (for bus-readable/writable registers)
    input  logic        pclk,
    input  logic        preset_n,
    input  logic        psel,
    input  logic        penable,
    input  logic        pwrite,
    input  logic [3:0]  paddr,
    input  logic [31:0] pwdata,
    output logic [31:0] prdata,
    output logic        pready,
    output logic        pslverr,

    // Optical Transceiver Inputs
    input  logic        laser_enable,
    input  logic        laser_power_good,
    input  logic        receiver_lock,

    // Temperature Sensor
    input  logic signed [7:0] temperature_c,

    // Optical Data Interface
    input  logic [31:0] optical_data_in,
    input  logic        data_valid,

    // Optical Output
    output logic [31:0] optical_data_out,

    // Thermal Control
    output logic        heater_enable,
    output logic        cooler_enable,

    // Link Status
    output logic        link_up,
    output logic        fault_flag,

    // Monitoring Registers (bus-readable)
    output logic [31:0] STATUS_REG,
    output logic [31:0] ERROR_REG,
    output logic [31:0] CTRL_REG,

    // FSM debug
    output logic [2:0]  state,
    output logic        any_fault_dbg
);

    
    // State encoding
   
    localparam logic [2:0] IDLE          = 3'd0;
    localparam logic [2:0] LASER_STARTUP = 3'd1;
    localparam logic [2:0] LINK_TRAINING = 3'd2;
    localparam logic [2:0] DATA_TRANSFER = 3'd3;
    localparam logic [2:0] FAULT_STATE   = 3'd4;


    // Internal fault signals
  
    logic laser_fault;
    logic receiver_fault;
    logic temperature_fault;
    logic any_fault;

    assign any_fault_dbg = any_fault;

   
    // Combinatorial fault detection
   
    always_comb begin
        laser_fault       = laser_enable && !laser_power_good;
        receiver_fault    = (state == DATA_TRANSFER) && !receiver_lock;
        temperature_fault = (temperature_c > 70);

        any_fault = laser_fault | receiver_fault | temperature_fault;
    end


    // FSM
   
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            state            <= IDLE;
            link_up          <= 1'b0;
            fault_flag       <= 1'b0;
            optical_data_out <= 32'h0;
        end else begin
            case (state)
                IDLE: begin
                    link_up    <= 1'b0;
                    fault_flag <= 1'b0;
                    if (laser_enable)
                        state <= LASER_STARTUP;
                end

                LASER_STARTUP: begin
                    if (any_fault)
                        state <= FAULT_STATE;
                    else if (laser_power_good)
                        state <= LINK_TRAINING;
                end

                LINK_TRAINING: begin
                    if (any_fault)
                        state <= FAULT_STATE;
                    else if (receiver_lock)
                        state <= DATA_TRANSFER;
                end

                DATA_TRANSFER: begin
                    link_up <= 1'b1;

                    // Register the data when valid
                    if (data_valid)
                        optical_data_out <= optical_data_in;

                    if (any_fault)
                        state <= FAULT_STATE;
                end

                FAULT_STATE: begin
                    link_up <= 1'b0;
                    
                    // Recovery requires BOTH:
                    // 1. No active faults (!any_fault)
                    // 2. Software clear bit asserted (ctrl_reg[0])
                    if (!any_fault && ctrl_reg[0]) begin
                        state      <= LASER_STARTUP;
                        fault_flag <= 1'b0; // Clear sticky fault
                    end else begin
                        fault_flag <= 1'b1; // Remain sticky
                    end
                end

                default: state <= IDLE;
            endcase
        end
    end

    
    // Thermal control (combinatorial)
    
    always_comb begin
        heater_enable = (temperature_c < 20);
        cooler_enable = (temperature_c > 70);
    end

    // APB Slave Logic (1-cycle access)
    
    logic [31:0] ctrl_reg;

    always_ff @(posedge pclk or negedge preset_n) begin
        if (!preset_n) begin
            ctrl_reg <= 32'h0;
            prdata   <= 32'h0;
            pready   <= 1'b0;
            pslverr  <= 1'b0;
        end else begin
            // Ready during setup phase for 1-cycle access
            pready <= psel && !penable;
            
            if (psel && penable) begin
                if (pwrite) begin
                    pslverr <= 1'b0;
                    case (paddr)
                        4'h8: ctrl_reg <= pwdata; // CTRL_REG write
                        default: pslverr <= 1'b1;
                    endcase
                end else begin
                    pslverr <= 1'b0;
                    case (paddr)
                        4'h0: prdata <= STATUS_REG;
                        4'h4: prdata <= ERROR_REG;
                        4'h8: prdata <= ctrl_reg;
                        default: begin
                            prdata  <= 32'h0;
                            pslverr <= 1'b1;
                        end
                    endcase
                end
            end
        end
    end

    assign CTRL_REG = ctrl_reg;

    // Status & Error Registers (bus-readable sequential registers)
   
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            STATUS_REG <= 32'h0;
            ERROR_REG  <= 32'h0;
        end else begin
            // STATUS_REG
            STATUS_REG[0]   <= link_up;
            STATUS_REG[1]   <= laser_enable;
            STATUS_REG[2]   <= laser_power_good;
            STATUS_REG[3]   <= receiver_lock;
            STATUS_REG[4]   <= heater_enable;
            STATUS_REG[5]   <= cooler_enable;
            STATUS_REG[7:6] <= state[1:0];          // optional extra visibility

            // ERROR_REG
            ERROR_REG[0]    <= laser_fault;
            ERROR_REG[1]    <= receiver_fault;
            ERROR_REG[2]    <= temperature_fault;
            ERROR_REG[3]    <= fault_flag;          // sticky fault indication
        end
    end

endmodule