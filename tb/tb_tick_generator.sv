`timescale 1ns / 1ps

interface tick_gen_interface (
    input logic clk
);
    logic reset;
    logic tick_out;
endinterface

class transaction;

    bit reset;

    bit tick_out;

    function void display(string name);
        $display("%t : [%s] reset = %b, tick_out = %b", $time, name, reset,
                 tick_out);
    endfunction  //new()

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

    transaction                tr;
    mailbox #(transaction)     gen2drv_mbox;
    virtual tick_gen_interface tick_gen_if;

    function new(mailbox#(transaction) gen2drv_mbox,
                 virtual tick_gen_interface tick_gen_if);
        this.gen2drv_mbox = gen2drv_mbox;
        this.tick_gen_if  = tick_gen_if;
    endfunction  //new()

    task preset();
        tick_gen_if.reset <= 1;
        @(posedge tick_gen_if.clk);
        @(posedge tick_gen_if.clk);
        tick_gen_if.reset <= 0;
        @(posedge tick_gen_if.clk);
    endtask  //

    task run();
        forever begin
            gen2drv_mbox.get(tr);
            @(posedge tick_gen_if.clk);
            tr.display("DRV");
            tick_gen_if.reset <= tr.reset;
        end
    endtask  //
endclass  //driver

class monitor;

    transaction                tr;
    mailbox #(transaction)     mon2scb_mbox;
    virtual tick_gen_interface tick_gen_if;

    function new(mailbox#(transaction) mon2scb_mbox,
                 virtual tick_gen_interface tick_gen_if);
        this.mon2scb_mbox = mon2scb_mbox;
        this.tick_gen_if  = tick_gen_if;
    endfunction  //new()

    task run();
        forever begin
            tr = new();
            @(posedge tick_gen_if.clk);
            tr.reset    = tick_gen_if.reset;
            tr.tick_out = tick_gen_if.tick_out;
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
            if (tr.reset) begin
                tick_cnt = 0;
                pass_cnt = 0;
                fail_cnt = 0;
            end else begin
                tick_cnt++;
                if (tr.tick_out) begin
                    if (tick_cnt == 1_000_000) begin
                        $display("%t : [SCB] PASS reset = %b, tick_out = %b",
                                 $time, tr.reset, tr.tick_out);
                        pass_cnt++;
                    end else begin
                        $display("%t : [SCB] FAIL reset = %b, tick_out = %b",
                                 $time, tr.reset, tr.tick_out);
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

    function new(virtual tick_gen_interface tick_gen_if);
        gen2drv_mbox = new();
        mon2scb_mbox = new();
        gen          = new(gen2drv_mbox, gen_next_ev);
        drv          = new(gen2drv_mbox, tick_gen_if);
        mon          = new(mon2scb_mbox, tick_gen_if);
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

module tb_tick_generator ();

    logic clk;
    tick_gen_interface tick_gen_if (clk);

    environment env;

    Tick_generator #(
        .CLK_FREQ (100_000_000),
        .TICK_FREQ(100)
    ) dut (
        .clk     (clk),
        .reset   (tick_gen_if.reset),
        .tick_out(tick_gen_if.tick_out)
    );

    always #5 clk = ~clk;

    initial begin
        clk = 0;
        env = new(tick_gen_if);
        env.run();
    end

endmodule
