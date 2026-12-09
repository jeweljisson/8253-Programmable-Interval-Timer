`timescale 1ns / 1ps

module TIMER_8253 #(
    parameter integer CLK_HZ = 100000000,
    parameter integer COUNTER0_TICK_HZ = 1,
    parameter integer COUNTER1_TICK_HZ = 2,
    parameter integer COUNTER2_TICK_HZ = 5,
    parameter integer DEBOUNCE_CYCLES = 1000000
) (
    input  wire       CLK_50MHZ,
    input  wire [7:0] SW,
    input  wire       BTN_NORTH,
    input  wire       BTN_SOUTH,
    input  wire       BTN_WEST,
    input  wire       ROT_CENTER,
    output wire [7:0] LED
);

    reg [1:0] reset_pipe;
    always @(posedge CLK_50MHZ or posedge ROT_CENTER) begin
        if (ROT_CENTER)
            reset_pipe <= 2'b11;
        else
            reset_pipe <= {reset_pipe[0], 1'b0};
    end
    wire reset = reset_pipe[1];

    wire accept_pulse;
    wire run_pulse;
    wire [2:0] gate_level;

    button_one_pulse #(.DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)) u_btn_accept (
        .clk(CLK_50MHZ), .reset(reset), .button_async(BTN_NORTH), .pulse(accept_pulse)
    );
    button_one_pulse #(.DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)) u_btn_run (
        .clk(CLK_50MHZ), .reset(reset), .button_async(BTN_SOUTH), .pulse(run_pulse)
    );

    button_debounced_level #(.DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)) u_gate0 (
        .clk(CLK_50MHZ), .reset(reset), .button_async(SW[5]), .level(gate_level[0])
    );
    button_debounced_level #(.DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)) u_gate1 (
        .clk(CLK_50MHZ), .reset(reset), .button_async(SW[6]), .level(gate_level[1])
    );
    button_debounced_level #(.DEBOUNCE_CYCLES(DEBOUNCE_CYCLES)) u_gate2 (
        .clk(CLK_50MHZ), .reset(reset), .button_async(SW[7]), .level(gate_level[2])
    );

    reg [31:0] counter0_divider;
    reg [31:0] counter1_divider;
    reg [31:0] counter2_divider;
    reg [2:0]  tick_counter;

    reg [31:0] monitor_divider;
    reg        clk_1hz_indicator;

    always @(posedge CLK_50MHZ or posedge reset) begin
        if (reset) begin
            counter0_divider <= 32'd0;
            counter1_divider <= 32'd0;
            counter2_divider <= 32'd0;
            tick_counter     <= 3'b000;
            monitor_divider  <= 32'd0;
            clk_1hz_indicator <= 1'b0;
        end else begin
            if (counter0_divider >= (CLK_HZ / COUNTER0_TICK_HZ) - 1) begin
                counter0_divider <= 32'd0;
                tick_counter[0] <= 1'b1;
            end else begin
                counter0_divider <= counter0_divider + 1'b1;
                tick_counter[0] <= 1'b0;
            end

            if (counter1_divider >= (CLK_HZ / COUNTER1_TICK_HZ) - 1) begin
                counter1_divider <= 32'd0;
                tick_counter[1] <= 1'b1;
            end else begin
                counter1_divider <= counter1_divider + 1'b1;
                tick_counter[1] <= 1'b0;
            end

            if (counter2_divider >= (CLK_HZ / COUNTER2_TICK_HZ) - 1) begin
                counter2_divider <= 32'd0;
                tick_counter[2] <= 1'b1;
            end else begin
                counter2_divider <= counter2_divider + 1'b1;
                tick_counter[2] <= 1'b0;
            end

            if (monitor_divider >= (CLK_HZ / 2) - 1) begin
                monitor_divider <= 32'd0;
                clk_1hz_indicator <= ~clk_1hz_indicator;
            end else begin
                monitor_divider <= monitor_divider + 1'b1;
            end
        end
    end

    reg [23:0] digit_buffer;
    reg [2:0]  digit_count;
    reg [2:0]  required_digits;
    reg        entry_ready;
    reg        error_flag;

    wire [7:0] entry_control_word =
        (required_digits == 3'd2) ? digit_buffer[7:0] :
        (required_digits == 3'd4) ? digit_buffer[15:8] :
                                    digit_buffer[23:16];

    wire [15:0] entry_count =
        (required_digits == 3'd2) ? 16'h0000 :
        (required_digits == 3'd4) ?
            ((entry_control_word[5:4] == 2'b10) ?
                {digit_buffer[7:0], 8'h00} : {8'h00, digit_buffer[7:0]}) :
            digit_buffer[15:0];
    wire [2:0]  entry_mode_raw     = entry_control_word[3:1];
    wire [2:0]  entry_mode_norm =
        (entry_mode_raw == 3'd6) ? 3'd2 :
        (entry_mode_raw == 3'd7) ? 3'd3 : entry_mode_raw;

    wire entry_bcd_low_valid = (entry_count[7:4] <= 4'd9) &&
                               (entry_count[3:0] <= 4'd9);
    wire entry_bcd_high_valid = (entry_count[15:12] <= 4'd9) &&
                                (entry_count[11:8] <= 4'd9);
    wire entry_bcd_all_valid = entry_bcd_low_valid && entry_bcd_high_valid;
    wire entry_count_format_valid =
        !entry_control_word[0] ||
        (entry_control_word[5:4] == 2'b00) ||
        ((entry_control_word[5:4] == 2'b01) && entry_bcd_low_valid) ||
        ((entry_control_word[5:4] == 2'b10) && entry_bcd_high_valid) ||
        ((entry_control_word[5:4] == 2'b11) && entry_bcd_all_valid);
    wire [15:0] entry_selected_count =
        (entry_control_word[5:4] == 2'b01) ? {8'h00, entry_count[7:0]} :
        (entry_control_word[5:4] == 2'b10) ? {entry_count[15:8], 8'h00} :
                                             entry_count;
    wire entry_count_min_valid =
        (entry_control_word[5:4] == 2'b00) ||
        !(((entry_mode_norm == 3'd2) || (entry_mode_norm == 3'd3)) &&
          (entry_selected_count == 16'd1));

    wire entry_valid = entry_ready &&
                       (entry_control_word[7:6] != 2'b11) &&
                       entry_count_format_valid && entry_count_min_valid;

    reg [7:0]  active_control_word;
    reg [15:0] active_count;

    localparam [2:0] P_IDLE = 3'd0,
                     P_CTRL = 3'd1,
                     P_GAP1 = 3'd2,
                     P_LSB  = 3'd3,
                     P_GAP2 = 3'd4,
                     P_MSB  = 3'd5,
                     P_DONE = 3'd6;
    reg [2:0] prog_state;
    wire busy = (prog_state != P_IDLE);

    reg        cs_n;
    reg        rd_n;
    reg        wr_n;
    reg [1:0]  addr;
    reg [7:0]  data_in;
    wire [7:0] data_out_unused;
    wire       data_oe_unused;
    wire [2:0] pit_out;

    wire [2:0] pit_gate = gate_level;

    always @* begin
        cs_n   = 1'b1;
        rd_n   = 1'b1;
        wr_n   = 1'b1;
        addr   = 2'b00;
        data_in = 8'h00;

        case (prog_state)
            P_CTRL: begin
                cs_n = 1'b0;
                wr_n = 1'b0;
                addr = 2'b11;
                data_in = active_control_word;
            end
            P_LSB: begin
                cs_n = 1'b0;
                wr_n = 1'b0;
                addr = {1'b0, active_control_word[7:6]};
                data_in = active_count[7:0];
            end
            P_MSB: begin
                cs_n = 1'b0;
                wr_n = 1'b0;
                addr = {1'b0, active_control_word[7:6]};
                data_in = active_count[15:8];
            end
            default: begin
                cs_n = 1'b1;
                wr_n = 1'b1;
                rd_n = 1'b1;
                addr = 2'b00;
                data_in = 8'h00;
            end
        endcase
    end

    pit8253_binary_core u_pit8253 (
        .clk(CLK_50MHZ),
        .reset(reset),
        .tick_counter(tick_counter),
        .gate(pit_gate),
        .cs_n(cs_n),
        .rd_n(rd_n),
        .wr_n(wr_n),
        .addr(addr),
        .data_in(data_in),
        .data_out(data_out_unused),
        .data_oe(data_oe_unused),
        .out(pit_out)
    );

    always @(posedge CLK_50MHZ or posedge reset) begin
        if (reset) begin
            digit_buffer <= 24'd0;
            digit_count <= 3'd0;
            required_digits <= 3'd6;
            entry_ready <= 1'b0;
            error_flag <= 1'b0;
            active_control_word <= 8'h36;
            active_count <= 16'd4;
            prog_state <= P_IDLE;
        end else begin
            if (accept_pulse && !entry_ready && (prog_state == P_IDLE)) begin
                digit_buffer <= {digit_buffer[19:0], SW[3:0]};
                error_flag <= 1'b0;

                if (digit_count == 3'd1) begin
                    case (digit_buffer[1:0])
                        2'b00: begin
                            required_digits <= 3'd2;
                            digit_count <= 3'd2;
                            entry_ready <= 1'b1;
                        end
                        2'b01, 2'b10: begin
                            required_digits <= 3'd4;
                            digit_count <= 3'd2;
                        end
                        default: begin
                            required_digits <= 3'd6;
                            digit_count <= 3'd2;
                        end
                    endcase
                end else if (digit_count == (required_digits - 1'b1)) begin
                    digit_count <= digit_count + 1'b1;
                    entry_ready <= 1'b1;
                end else begin
                    digit_count <= digit_count + 1'b1;
                end
            end

            case (prog_state)
                P_IDLE: begin
                    if (run_pulse) begin
                        if (!entry_ready) begin
                            error_flag <= 1'b1;
                        end else if (!entry_valid) begin
                            error_flag <= 1'b1;
                            digit_buffer <= 24'd0;
                            digit_count <= 3'd0;
                            required_digits <= 3'd6;
                            entry_ready <= 1'b0;
                        end else begin
                            active_control_word <= entry_control_word;
                            active_count <= entry_selected_count;
                            error_flag <= 1'b0;
                            digit_buffer <= 24'd0;
                            digit_count <= 3'd0;
                            required_digits <= 3'd6;
                            entry_ready <= 1'b0;
                            prog_state <= P_CTRL;
                        end
                    end
                end
                P_CTRL: prog_state <= P_GAP1;
                P_GAP1: begin
                    case (active_control_word[5:4])
                        2'b00: prog_state <= P_DONE;
                        2'b01: prog_state <= P_LSB;
                        2'b10: prog_state <= P_MSB;
                        2'b11: prog_state <= P_LSB;
                        default: prog_state <= P_DONE;
                    endcase
                end
                P_LSB: begin
                    if (active_control_word[5:4] == 2'b11)
                        prog_state <= P_GAP2;
                    else
                        prog_state <= P_DONE;
                end
                P_GAP2: prog_state <= P_MSB;
                P_MSB:  prog_state <= P_DONE;
                P_DONE: prog_state <= P_IDLE;
                default: prog_state <= P_IDLE;
            endcase
        end
    end

    assign LED[2:0] = pit_out;
    assign LED[3]   = entry_ready;
    assign LED[4]   = busy;
    assign LED[5]   = error_flag;
    assign LED[6]   = gate_level[0];
    assign LED[7]   = clk_1hz_indicator;

endmodule

module button_one_pulse #(
    parameter integer DEBOUNCE_CYCLES = 500000
) (
    input  wire clk,
    input  wire reset,
    input  wire button_async,
    output reg  pulse
);
    reg sync_1;
    reg sync_2;
    reg stable_level;
    reg [19:0] debounce_count;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            sync_1 <= 1'b0;
            sync_2 <= 1'b0;
            stable_level <= 1'b0;
            debounce_count <= 20'd0;
            pulse <= 1'b0;
        end else begin
            sync_1 <= button_async;
            sync_2 <= sync_1;
            pulse <= 1'b0;

            if (sync_2 == stable_level) begin
                debounce_count <= 20'd0;
            end else if (debounce_count == DEBOUNCE_CYCLES - 1) begin
                debounce_count <= 20'd0;
                stable_level <= sync_2;
                if (sync_2)
                    pulse <= 1'b1;
            end else begin
                debounce_count <= debounce_count + 1'b1;
            end
        end
    end
endmodule

module button_debounced_level #(
    parameter integer DEBOUNCE_CYCLES = 1000000
) (
    input  wire clk,
    input  wire reset,
    input  wire button_async,
    output reg  level
);
    reg sync_1;
    reg sync_2;
    reg [19:0] debounce_count;

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            sync_1 <= 1'b0;
            sync_2 <= 1'b0;
            level <= 1'b0;
            debounce_count <= 20'd0;
        end else begin
            sync_1 <= button_async;
            sync_2 <= sync_1;

            if (sync_2 == level) begin
                debounce_count <= 20'd0;
            end else if (debounce_count >= DEBOUNCE_CYCLES - 1) begin
                debounce_count <= 20'd0;
                level <= sync_2;
            end else begin
                debounce_count <= debounce_count + 1'b1;
            end
        end
    end
endmodule

module pit8253_binary_core (
    input  wire       clk,
    input  wire       reset,
    input  wire [2:0] tick_counter,
    input  wire [2:0] gate,
    input  wire       cs_n,
    input  wire       rd_n,
    input  wire       wr_n,
    input  wire [1:0] addr,
    input  wire [7:0] data_in,
    output reg  [7:0] data_out,
    output reg        data_oe,
    output wire [2:0] out
);
    reg [15:0] count       [0:2];
    reg [15:0] reload      [0:2];
    reg [15:0] count_latch [0:2];
    reg [7:0]  write_lsb   [0:2];
    reg [15:0] phase_count [0:2];
    reg [2:0]  mode        [0:2];
    reg        bcd_mode    [0:2];
    reg [1:0]  rw_format   [0:2];
    reg        write_phase [0:2];
    reg        load_pending[0:2];
    reg        latch_valid [0:2];
    reg        read_msb    [0:2];
    reg        running     [0:2];
    reg        gate_prev   [0:2];
    reg        strobe_low  [0:2];
    reg [2:0]  out_reg;
    reg        wr_seen;
    reg        rd_seen;
    integer i;

    assign out = out_reg;

    function [2:0] normalize_mode;
        input [2:0] m;
        begin
            case (m)
                3'd6: normalize_mode = 3'd2;
                3'd7: normalize_mode = 3'd3;
                default: normalize_mode = m;
            endcase
        end
    endfunction

    function [15:0] bcd_to_binary_count;
        input [15:0] packed_bcd;
        begin
            if (packed_bcd == 16'h0000) begin
                bcd_to_binary_count = 16'd10000;
            end else begin
                bcd_to_binary_count =
                    (packed_bcd[15:12] * 16'd1000) +
                    (packed_bcd[11:8]  * 16'd100)  +
                    (packed_bcd[7:4]   * 16'd10)   +
                     packed_bcd[3:0];
            end
        end
    endfunction

    function [15:0] binary_to_bcd_count;
        input [15:0] binary_value;
        reg [15:0] remainder;
        reg [3:0] thousands;
        reg [3:0] hundreds;
        reg [3:0] tens;
        reg [3:0] ones;
        begin
            if (binary_value >= 16'd10000) begin
                binary_to_bcd_count = 16'h0000;
            end else begin
                remainder = binary_value;
                thousands = remainder / 16'd1000;
                remainder = remainder % 16'd1000;
                hundreds = remainder / 16'd100;
                remainder = remainder % 16'd100;
                tens = remainder / 16'd10;
                ones = remainder % 16'd10;
                binary_to_bcd_count = {thousands, hundreds, tens, ones};
            end
        end
    endfunction

    function [15:0] mode3_high_len;
        input [15:0] n;
        begin
            if (n == 16'd0)
                mode3_high_len = 16'h8000;
            else begin

                mode3_high_len = (n >> 1) + n[0];
            end
        end
    endfunction

    function [15:0] mode3_low_len;
        input [15:0] n;
        begin
            if (n == 16'd0)
                mode3_low_len = 16'h8000;
            else begin
                mode3_low_len = n >> 1;
                if (mode3_low_len == 16'd0)
                    mode3_low_len = 16'd1;
            end
        end
    endfunction

    reg [15:0] read_count_value;
    always @* begin
        data_out = 8'h00;
        data_oe = 1'b0;
        read_count_value = 16'h0000;
        if (!cs_n && !rd_n && (addr != 2'b11)) begin
            data_oe = 1'b1;
            case (rw_format[addr])
                2'b01: begin
                    read_count_value = latch_valid[addr] ? count_latch[addr] : count[addr];
                    if (bcd_mode[addr])
                        read_count_value = binary_to_bcd_count(read_count_value);
                    data_out = read_count_value[7:0];
                end
                2'b10: begin
                    read_count_value = latch_valid[addr] ? count_latch[addr] : count[addr];
                    if (bcd_mode[addr])
                        read_count_value = binary_to_bcd_count(read_count_value);
                    data_out = read_count_value[15:8];
                end
                2'b11: begin
                    if (latch_valid[addr])
                        read_count_value = count_latch[addr];
                    else
                        read_count_value = count[addr];
                    if (bcd_mode[addr])
                        read_count_value = binary_to_bcd_count(read_count_value);
                    data_out = read_msb[addr] ? read_count_value[15:8]
                                              : read_count_value[7:0];
                end
                default: data_out = 8'h00;
            endcase
        end
    end

    always @(posedge clk or posedge reset) begin
        if (reset) begin
            wr_seen <= 1'b0;
            rd_seen <= 1'b0;
            out_reg <= 3'b111;
            for (i = 0; i < 3; i = i + 1) begin
                count[i] <= 16'd0;
                reload[i] <= 16'd0;
                count_latch[i] <= 16'd0;
                write_lsb[i] <= 8'd0;
                phase_count[i] <= 16'd0;
                mode[i] <= 3'd0;
                bcd_mode[i] <= 1'b0;
                rw_format[i] <= 2'b11;
                write_phase[i] <= 1'b0;
                load_pending[i] <= 1'b0;
                latch_valid[i] <= 1'b0;
                read_msb[i] <= 1'b0;
                running[i] <= 1'b0;
                gate_prev[i] <= 1'b0;
                strobe_low[i] <= 1'b0;
            end
        end else begin

            if (cs_n || wr_n)
                wr_seen <= 1'b0;
            else if (!wr_seen) begin
                wr_seen <= 1'b1;
                if (addr == 2'b11) begin

                    if (data_in[7:6] != 2'b11) begin
                        if (data_in[5:4] == 2'b00) begin
                            count_latch[data_in[7:6]] <= count[data_in[7:6]];
                            latch_valid[data_in[7:6]] <= 1'b1;
                            read_msb[data_in[7:6]] <= 1'b0;
                        end else begin
                            rw_format[data_in[7:6]] <= data_in[5:4];
                            mode[data_in[7:6]] <= normalize_mode(data_in[3:1]);
                            bcd_mode[data_in[7:6]] <= data_in[0];
                            write_phase[data_in[7:6]] <= 1'b0;
                            latch_valid[data_in[7:6]] <= 1'b0;
                            read_msb[data_in[7:6]] <= 1'b0;
                        end
                    end
                end else begin
                    case (rw_format[addr])
                        2'b01: begin
                            reload[addr] <= bcd_mode[addr]
                                          ? bcd_to_binary_count({8'h00, data_in})
                                          : {8'h00, data_in};
                            load_pending[addr] <= 1'b1;
                            write_phase[addr] <= 1'b0;
                        end
                        2'b10: begin
                            reload[addr] <= bcd_mode[addr]
                                          ? bcd_to_binary_count({data_in, 8'h00})
                                          : {data_in, 8'h00};
                            load_pending[addr] <= 1'b1;
                            write_phase[addr] <= 1'b0;
                        end
                        2'b11: begin
                            if (!write_phase[addr]) begin
                                write_lsb[addr] <= data_in;
                                write_phase[addr] <= 1'b1;
                            end else begin
                                reload[addr] <= bcd_mode[addr]
                                              ? bcd_to_binary_count({data_in, write_lsb[addr]})
                                              : {data_in, write_lsb[addr]};
                                load_pending[addr] <= 1'b1;
                                write_phase[addr] <= 1'b0;
                            end
                        end
                        default: begin
                        end
                    endcase
                end
            end

            if (cs_n || rd_n)
                rd_seen <= 1'b0;
            else if (!rd_seen && (addr != 2'b11)) begin
                rd_seen <= 1'b1;
                if (rw_format[addr] == 2'b11) begin
                    if (!read_msb[addr]) begin
                        read_msb[addr] <= 1'b1;
                    end else begin
                        read_msb[addr] <= 1'b0;
                        latch_valid[addr] <= 1'b0;
                    end
                end else begin
                    latch_valid[addr] <= 1'b0;
                end
            end

            for (i = 0; i < 3; i = i + 1) begin
                gate_prev[i] <= gate[i];

                if (load_pending[i]) begin
                    load_pending[i] <= 1'b0;
                    count[i] <= reload[i];
                    strobe_low[i] <= 1'b0;
                    case (mode[i])
                        3'd0: begin out_reg[i] <= 1'b0; running[i] <= 1'b1; end
                        3'd1: begin out_reg[i] <= 1'b1; running[i] <= 1'b0; end
                        3'd2: begin out_reg[i] <= 1'b1; running[i] <= gate[i]; end
                        3'd3: begin
                            out_reg[i] <= 1'b1;
                            running[i] <= gate[i];
                            phase_count[i] <= mode3_high_len(reload[i]);
                        end
                        3'd4: begin out_reg[i] <= 1'b1; running[i] <= 1'b1; end
                        3'd5: begin out_reg[i] <= 1'b1; running[i] <= 1'b0; end
                        default: begin out_reg[i] <= 1'b1; running[i] <= 1'b0; end
                    endcase
                end else if (((mode[i] == 3'd1) || (mode[i] == 3'd5)) &&
                             gate[i] && !gate_prev[i]) begin

                    count[i] <= reload[i];
                    running[i] <= 1'b1;
                    strobe_low[i] <= 1'b0;
                    if (mode[i] == 3'd1)
                        out_reg[i] <= 1'b0;
                    else
                        out_reg[i] <= 1'b1;
                end else if (((mode[i] == 3'd2) || (mode[i] == 3'd3)) && !gate[i]) begin

                    running[i] <= 1'b0;
                    out_reg[i] <= 1'b1;
                    count[i] <= reload[i];
                    phase_count[i] <= mode3_high_len(reload[i]);
                end else if (((mode[i] == 3'd2) || (mode[i] == 3'd3)) &&
                             gate[i] && !gate_prev[i]) begin

                    running[i] <= 1'b1;
                    out_reg[i] <= 1'b1;
                    count[i] <= reload[i];
                    phase_count[i] <= mode3_high_len(reload[i]);
                end else if (tick_counter[i]) begin
                    case (mode[i])

                        3'd0: begin // Mode 0
                            if (running[i] && gate[i]) begin
                                if (count[i] == 16'd1) begin
                                    count[i] <= 16'd0;
                                    out_reg[i] <= 1'b1;
                                    running[i] <= 1'b0;
                                end else begin
                                    count[i] <= count[i] - 16'd1;
                                end
                            end
                        end

                        3'd1: begin // Mode 1
                            if (running[i]) begin
                                if (count[i] == 16'd1) begin
                                    count[i] <= 16'd0;
                                    out_reg[i] <= 1'b1;
                                    running[i] <= 1'b0;
                                end else begin
                                    count[i] <= count[i] - 16'd1;
                                end
                            end
                        end

                        3'd2: begin // Mode 2
                            if (gate[i]) begin
                                if (!running[i]) begin
                                    count[i] <= reload[i];
                                    running[i] <= 1'b1;
                                    out_reg[i] <= 1'b1;
                                end else if (!out_reg[i]) begin
                                    out_reg[i] <= 1'b1;
                                    count[i] <= reload[i] - 16'd1;
                                end else if (count[i] == 16'd1) begin
                                    out_reg[i] <= 1'b0;
                                    count[i] <= reload[i];
                                end else begin
                                    count[i] <= count[i] - 16'd1;
                                end
                            end
                        end

                        3'd3: begin // Mode 3
                            if (gate[i]) begin
                                if (!running[i]) begin
                                    running[i] <= 1'b1;
                                    out_reg[i] <= 1'b1;
                                    phase_count[i] <= mode3_high_len(reload[i]);
                                    count[i] <= reload[i];
                                end else if (phase_count[i] <= 16'd1) begin
                                    out_reg[i] <= ~out_reg[i];
                                    if (out_reg[i])
                                        phase_count[i] <= mode3_low_len(reload[i]);
                                    else
                                        phase_count[i] <= mode3_high_len(reload[i]);
                                    if (count[i] <= 16'd2)
                                        count[i] <= reload[i];
                                    else
                                        count[i] <= count[i] - 16'd2;
                                end else begin
                                    phase_count[i] <= phase_count[i] - 16'd1;
                                    if (count[i] <= 16'd2)
                                        count[i] <= reload[i];
                                    else
                                        count[i] <= count[i] - 16'd2;
                                end
                            end
                        end

                        3'd4: begin // Mode 4
                            if (strobe_low[i]) begin
                                out_reg[i] <= 1'b1;
                                strobe_low[i] <= 1'b0;
                                running[i] <= 1'b0;
                            end else if (running[i] && gate[i]) begin
                                if (count[i] == 16'd1) begin
                                    count[i] <= 16'd0;
                                    out_reg[i] <= 1'b0;
                                    strobe_low[i] <= 1'b1;
                                    running[i] <= 1'b0;
                                end else begin
                                    count[i] <= count[i] - 16'd1;
                                end
                            end
                        end

                        3'd5: begin // Mode 5
                            if (strobe_low[i]) begin
                                out_reg[i] <= 1'b1;
                                strobe_low[i] <= 1'b0;
                                running[i] <= 1'b0;
                            end else if (running[i]) begin
                                if (count[i] == 16'd1) begin
                                    count[i] <= 16'd0;
                                    out_reg[i] <= 1'b0;
                                    strobe_low[i] <= 1'b1;
                                    running[i] <= 1'b0;
                                end else begin
                                    count[i] <= count[i] - 16'd1;
                                end
                            end
                        end

                        default: begin
                            out_reg[i] <= 1'b1;
                            running[i] <= 1'b0;
                        end
                    endcase
                end
            end
        end
    end
endmodule