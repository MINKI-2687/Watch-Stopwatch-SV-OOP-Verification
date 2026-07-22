`timescale 1ns / 1ps

interface bcd_interface ();
    logic [3:0] bcd;
    logic [7:0] fnd_data;
endinterface

class transaction;

    rand bit [3:0] bcd;

    logic [7:0] fnd_data;

    function void display(string name);
        $display("%t : [%s] bcd = %d, fnd_data = %h", $time, name, bcd,
                 fnd_data);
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
            tr.randomize();
            gen2drv_mbox.put(tr);
            tr.display("GEN");
            @(gen_next_ev);
        end
    endtask  //
endclass  //generator

class driver;

    transaction            tr;
    mailbox #(transaction) gen2drv_mbox;
    event                  mon_next_ev;
    virtual bcd_interface  bcd_if;

    function new(mailbox#(transaction) gen2drv_mbox, event mon_next_ev,
                 virtual bcd_interface bcd_if);
        this.gen2drv_mbox = gen2drv_mbox;
        this.mon_next_ev  = mon_next_ev;
        this.bcd_if       = bcd_if;
    endfunction  //new()

    task run();
        forever begin
            gen2drv_mbox.get(tr);
            bcd_if.bcd = tr.bcd;
            tr.display("DRV");
            #10;
            ->mon_next_ev;
        end
    endtask  //
endclass  //driver

class monitor;

    transaction            tr;
    mailbox #(transaction) mon2scb_mbox;
    event                  mon_next_ev;
    virtual bcd_interface  bcd_if;

    function new(mailbox#(transaction) mon2scb_mbox, event mon_next_ev,
                 virtual bcd_interface bcd_if);
        this.mon2scb_mbox = mon2scb_mbox;
        this.mon_next_ev  = mon_next_ev;
        this.bcd_if       = bcd_if;
    endfunction  //new()

    task run();
        forever begin
            @(mon_next_ev);
            tr          = new();
            tr.bcd      = bcd_if.bcd;
            tr.fnd_data = bcd_if.fnd_data;
            mon2scb_mbox.put(tr);
            tr.display("MON");
        end
    endtask  //
endclass  //monitor

class scoreboard;

    transaction                  tr;
    mailbox #(transaction)       mon2scb_mbox;
    event                        gen_next_ev;

    bit                    [7:0] expected_data;
    int                          pass_cnt,      fail_cnt;

    function new(mailbox#(transaction) mon2scb_mbox, event gen_next_ev);
        this.mon2scb_mbox = mon2scb_mbox;
        this.gen_next_ev  = gen_next_ev;
    endfunction  //new()

    task run();
        forever begin
            mon2scb_mbox.get(tr);
            tr.display("SCB");
            case (tr.bcd)
                4'd0:    expected_data = 8'hC0;
                4'd1:    expected_data = 8'hF9;
                4'd2:    expected_data = 8'hA4;
                4'd3:    expected_data = 8'hB0;
                4'd4:    expected_data = 8'h99;
                4'd5:    expected_data = 8'h92;
                4'd6:    expected_data = 8'h82;
                4'd7:    expected_data = 8'hF8;
                4'd8:    expected_data = 8'h80;
                4'd9:    expected_data = 8'h90;
                4'd10:   expected_data = 8'hff;
                4'd11:   expected_data = 8'hff;
                4'd12:   expected_data = 8'hff;
                4'd13:   expected_data = 8'hff;
                4'd14:   expected_data = 8'h7f;
                4'd15:   expected_data = 8'hff;
                default: expected_data = 8'hFF;
            endcase
            if (expected_data == tr.fnd_data) begin
                $display("%t : PASS! expected_data = %h, fnd_data = %h", $time,
                         expected_data, tr.fnd_data);
                pass_cnt++;
            end else begin
                $display("%t : FAIL! expected_data = %h, fnd_data = %h", $time,
                         expected_data, tr.fnd_data);
                fail_cnt++;
            end
            ->gen_next_ev;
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
    event                  mon_next_ev;

    int                    i;

    function new(virtual bcd_interface bcd_if);
        gen2drv_mbox = new();
        mon2scb_mbox = new();
        gen          = new(gen2drv_mbox, gen_next_ev);
        drv          = new(gen2drv_mbox, mon_next_ev, bcd_if);
        mon          = new(mon2scb_mbox, mon_next_ev, bcd_if);
        scb          = new(mon2scb_mbox, gen_next_ev);
    endfunction  //new()

    task run();
        i = 50;
        fork
            gen.run(i);
            drv.run();
            mon.run();
            scb.run();
        join_any
        #10;
        $display("__________________________");
        $display("** bcd     Verification **");
        $display("--------------------------");
        $display("** Total Test cnt = %3d **", i);
        $display("** Total pass cnt = %3d **", scb.pass_cnt);
        $display("** Total fail cnt = %3d **", scb.fail_cnt);
        $display("--------------------------");
        $stop;
    endtask  //
endclass  //environment

module tb_bcd ();

    environment env;
    bcd_interface bcd_if ();

    bcd dut (
        .bcd     (bcd_if.bcd),
        .fnd_data(bcd_if.fnd_data)
    );

    initial begin
        env = new(bcd_if);
        env.run();
    end

endmodule
