`timescale 1ns/1ps

module OpticalTransceiverController(

    input  logic clk,
    input  logic rst_n,

    // Optical module inputs
    input  logic laser_enable,
    input  logic laser_power_good,
    input  logic receiver_lock,

    // Temperature monitor
    input  logic signed [7:0] temperature_c,

    // Optical data
    input  logic [31:0] optical_data_in,
    input  logic data_valid,


    // Outputs
    output logic [31:0] optical_data_out,

    output logic heater_enable,
    output logic cooler_enable,

    output logic link_up,
    output logic fault_flag,


    // Monitoring registers
    output logic [31:0] STATUS_REG,
    output logic [31:0] ERROR_REG,

    // FSM state
    output logic [2:0] state

);



localparam IDLE          = 3'd0;
localparam LASER_STARTUP = 3'd1;
localparam LINK_TRAINING = 3'd2;
localparam DATA_TRANSFER = 3'd3;
localparam FAULT         = 3'd4;



logic laser_fault;
logic receiver_fault;
logic temperature_fault;



//==============================
// FSM
//==============================

always_ff @(posedge clk or negedge rst_n)
begin

    if(!rst_n)
    begin

        state <= IDLE;

        link_up <= 1'b0;
        fault_flag <= 1'b0;

        optical_data_out <= 32'h00000000;

    end


    else
    begin


        case(state)


        IDLE:
        begin

            link_up <= 0;

            if(laser_enable)
                state <= LASER_STARTUP;

        end



        LASER_STARTUP:
        begin

            if(laser_power_good)

                state <= LINK_TRAINING;

            else

                state <= FAULT;

        end



        LINK_TRAINING:
        begin

            if(receiver_lock)

                state <= DATA_TRANSFER;

            else

                state <= FAULT;

        end



        DATA_TRANSFER:
        begin

            link_up <= 1;


            if(data_valid)

                optical_data_out <= optical_data_in;



            if(laser_fault || receiver_fault)

                state <= FAULT;


        end



        FAULT:
        begin

            link_up <= 0;

            fault_flag <= 1;

        end



        default:

            state <= IDLE;


        endcase


    end

end



//==============================
// Fault Detection
//==============================

always_comb
begin

    laser_fault = 1'b0;
    receiver_fault = 1'b0;
    temperature_fault = 1'b0;


    if(laser_enable && !laser_power_good)

        laser_fault = 1;


    if((state == DATA_TRANSFER) && !receiver_lock)

        receiver_fault = 1;


    if(temperature_c > 70)

        temperature_fault = 1;


end



//==============================
// Thermal Controller
//==============================

always_comb
begin

    heater_enable = 0;
    cooler_enable = 0;


    if(temperature_c < 20)

        heater_enable = 1;


    else if(temperature_c > 70)

        cooler_enable = 1;


end



//==============================
// Status Registers
//==============================

always_comb
begin

    STATUS_REG = 32'h00000000;

    ERROR_REG  = 32'h00000000;



    // STATUS REGISTER

    STATUS_REG[0] = link_up;
    STATUS_REG[1] = laser_enable;
    STATUS_REG[2] = laser_power_good;
    STATUS_REG[3] = receiver_lock;



    // ERROR REGISTER

    ERROR_REG[0] = laser_fault;
    ERROR_REG[1] = receiver_fault;
    ERROR_REG[2] = temperature_fault;



end


endmodule