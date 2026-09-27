`timescale 1ns/1ps
 
`include "uvm_macros.svh"
import uvm_pkg::*;
import cc_pkg::*;

module cc_uvm_top;
  logic clk;
  initial clk = 1'b0;
  always #5 clk = ~clk;

    cc_if vif (.clk(clk));

    initial begin
        vif.reset          = 1'b1;
        vif.cpu_read       = 1'b0;
        vif.cpu_write      = 1'b0;
        vif.cpu_address    = 32'b0;
        vif.cpu_write_data = 32'b0;
    end

    cache_controller_top dut (
        .clk            (vif.clk),
        .reset          (vif.reset),
        .cpu_read       (vif.cpu_read),
        .cpu_write      (vif.cpu_write),
        .cpu_address    (vif.cpu_address),
        .cpu_write_data (vif.cpu_write_data),
        .cpu_ready      (vif.cpu_ready),
        .cpu_read_data  (vif.cpu_read_data)
    );

    initial begin
        uvm_config_db #(virtual cc_if)::set(null, "*", "vif", vif);
        run_test("cc_test");
    end
endmodule