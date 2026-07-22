`timescale 1ns / 1ps

interface divider_interface (
    input logic clk
);
    logic reset;
    logic o_1khz;
endinterface

class transaction;

    bit reset;

    bit o_1khz;

    function void display(string name);
        $display("%t : [%s] reset = %h, o_1kHz = %h", $time, name, reset,
                 o_1khz);
    endfunction
endclass  //transaction

class generator;

    transaction            tr;
    mailbox #(transaction) gen2drv_mbox;
    event                  gen_next_ev;

    function new(mailbox#(transaction) gen2drv_mbox, event gen_next_ev);
        this.gen2drv_mbox = gen2drv_mbox;
        this.gen_next_ev  = gen_next_ev;
    endfunction  //new()

    task run(int run_count);
        repeat (run_count) begin
            tr = new();
            gen2drv_mbox.put(tr);
            tr.display("GEN");
            @(gen_next_ev);
        end
    endtask  //
endclass  //generator

class driver;

    transaction               tr;
    mailbox #(transaction)    gen2drv_mbox;
    virtual divider_interface divider_if;

    function new(mailbox#(transaction) gen2drv_mbox,
                 virtual divider_interface divider_if);
        this.gen2drv_mbox = gen2drv_mbox;
        this.divider_if   = divider_if;
    endfunction  //new()

    task preset();
        divider_if.reset <= 1;
        @(posedge divider_if.clk);
        @(posedge divider_if.clk);
        divider_if.reset <= 0;
        @(posedge divider_if.clk);
    endtask  //

    task run();
        forever begin
            gen2drv_mbox.get(tr);
            @(posedge divider_if.clk);
            tr.display("DRV");
            divider_if.reset <= tr.reset;
        end
    endtask  //
endclass  //driver

class monitor;

    transaction               tr;
    mailbox #(transaction)    mon2scb_mbox;
    virtual divider_interface divider_if;

    function new(mailbox#(transaction) mon2scb_mbox,
                 virtual divider_interface divider_if);
        this.mon2scb_mbox = mon2scb_mbox;
        this.divider_if   = divider_if;
    endfunction  //new()

    task run();
        forever begin
            @(posedge divider_if.clk);
            tr        = new();
            tr.reset  = divider_if.reset;
            tr.o_1khz = divider_if.o_1khz;
            //tr.display("MON");
            mon2scb_mbox.put(tr);
        end
    endtask  //
endclass  //monitor

class scoreboard;

    transaction            tr;
    mailbox #(transaction) mon2scb_mbox;
    event                  gen_next_ev;

    int                    tick_cnt,     pass_cnt, fail_cnt;

    function new(mailbox#(transaction) mon2scb_mbox, event gen_next_ev);
        this.mon2scb_mbox = mon2scb_mbox;
        this.gen_next_ev  = gen_next_ev;
    endfunction  //new()

    task run();
        forever begin
            mon2scb_mbox.get(tr);
            //tr.display("SCB");
            // reset 
            if (tr.reset) begin
                tick_cnt = 0;
                pass_cnt = 0;
                fail_cnt = 0;
            end else begin
                tick_cnt++;
                if (tr.o_1khz) begin
                    if (tick_cnt == 100_000) begin
                        $display("%t : [SCB] PASS reset = %b, o_1kHz = %b",
                                 $time, tr.reset, tr.o_1khz);
                        pass_cnt++;
                    end else begin
                        $display("%t : [SCB] FAIL.. tick_cnt = %d", $time,
                                 tick_cnt);
                        fail_cnt++;
                    end
                    tick_cnt = 0;
                    ->gen_next_ev;
                end
            end
        end
    endtask  //
endclass  //scoreboard

class environment;

    generator              gen;
    driver                 drv;
    monitor                mon;
    scoreboard             scb;

    mailbox #(transaction) gen2drv_mbox;
    mailbox #(transaction) mon2scb_mbox;

    event                  gen_next_ev;

    function new(virtual divider_interface divider_if);
        gen2drv_mbox = new();
        mon2scb_mbox = new();
        gen          = new(gen2drv_mbox, gen_next_ev);
        drv          = new(gen2drv_mbox, divider_if);
        mon          = new(mon2scb_mbox, divider_if);
        scb          = new(mon2scb_mbox, gen_next_ev);
    endfunction  //new()

    task run();
        drv.preset();
        fork
            gen.run(2);
            drv.run();
            mon.run();
            scb.run();
        join_any
        #10;
        $stop;
    endtask  //
endclass  //environment

module tb_clk_divider ();

    logic clk;
    divider_interface divider_if (clk);

    environment env;

    clk_divider dut (
        .clk   (clk),
        .reset (divider_if.reset),
        .o_1khz(divider_if.o_1khz)
    );

    always #5 clk = ~clk;

    initial begin
        clk = 0;
        env = new(divider_if);
        env.run();
    end

endmodule
