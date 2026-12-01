`timescale 1ns/1ps


module tb_OpticalTransceiverController;


logic clk;
logic rst_n;


logic laser_enable;
logic laser_power_good;
logic receiver_lock;


logic signed [7:0] temperature_c;


logic [31:0] optical_data_in;
logic data_valid;


logic [31:0] optical_data_out;


logic heater_enable;
logic cooler_enable;


logic link_up;
logic fault_flag;


logic [31:0] STATUS_REG;
logic [31:0] ERROR_REG;


logic [2:0] state;



OpticalTransceiverController DUT
(

.clk(clk),
.rst_n(rst_n),

.laser_enable(laser_enable),
.laser_power_good(laser_power_good),
.receiver_lock(receiver_lock),

.temperature_c(temperature_c),

.optical_data_in(optical_data_in),
.data_valid(data_valid),

.optical_data_out(optical_data_out),

.heater_enable(heater_enable),
.cooler_enable(cooler_enable),

.link_up(link_up),
.fault_flag(fault_flag),

.STATUS_REG(STATUS_REG),
.ERROR_REG(ERROR_REG),

.state(state)

);



always #5 clk = ~clk;



initial
begin


$dumpfile("optical_transceiver.vcd");

$dumpvars(0,tb_OpticalTransceiverController);



clk = 0;

rst_n = 0;


laser_enable = 0;
laser_power_good = 0;
receiver_lock = 0;


temperature_c = 25;


optical_data_in = 0;
data_valid = 0;



// RESET

#20;

rst_n = 1;



// LASER ON

#10;

laser_enable = 1;

laser_power_good = 1;



// RECEIVER LOCK

#20;

receiver_lock = 1;



// SEND DATA

#20;

data_valid = 1;

optical_data_in = 32'hABCD1234;



#20;

data_valid = 0;



// HIGH TEMP TEST

#20;

temperature_c = 80;



// LASER FAULT TEST

#20;

laser_power_good = 0;



#50;


$finish;


end


endmodule