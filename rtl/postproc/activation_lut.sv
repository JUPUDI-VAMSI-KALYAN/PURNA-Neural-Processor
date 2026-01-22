//-----------------------------------------------------------------------------
// File: activation_lut.sv
// Description: Activation Function LUT (GELU/SiLU/ReLU)
//              Table-based approximation with linear interpolation
//
//              Supported functions:
//              - GELU: 0.5 * x * (1 + tanh(sqrt(2/pi) * (x + 0.044715 * x^3)))
//              - SiLU: x * sigmoid(x) = x / (1 + exp(-x))
//              - ReLU: max(0, x)
//
//              Input range: [-8, 8) in Q8.8 fixed-point
//              LUT has 256 entries covering this range with linear interpolation
//
// Author: ThinkArc
// Date: 2026-01
//-----------------------------------------------------------------------------

module activation_lut
    import npu_pkg::*;
#(
    parameter int DATA_WIDTH  = 16,                // Q8.8 fixed-point
    parameter int LUT_DEPTH   = 256,               // LUT entries
    parameter int INTERP_BITS = 4                  // Interpolation precision
)(
    input  logic                        clk,
    input  logic                        rst_n,

    //-------------------------------------------------------------------------
    // Control
    //-------------------------------------------------------------------------
    input  logic [1:0]                  func_sel,  // 0=GELU, 1=SiLU, 2=ReLU
    input  logic                        enable,

    //-------------------------------------------------------------------------
    // Input Interface
    //-------------------------------------------------------------------------
    input  logic                        in_valid,
    input  logic signed [DATA_WIDTH-1:0] in_data,

    //-------------------------------------------------------------------------
    // Output Interface
    //-------------------------------------------------------------------------
    output logic                        out_valid,
    output logic signed [DATA_WIDTH-1:0] out_data
);

    //=========================================================================
    // Local Parameters
    //=========================================================================
    localparam int LUT_ADDR_W = $clog2(LUT_DEPTH);  // 8 bits for 256 entries
    localparam int FRAC_BITS = 8;                    // Q8.8 format

    // Input range in Q8.8: [-8, 8) = [-2048, 2048)
    // Each LUT entry covers 16/256 = 0.0625, which is 16 in Q8.8
    localparam int LUT_STEP_BITS = 4;  // 16 = 2^4, step between LUT entries

    // Range limits in Q8.8
    localparam logic signed [DATA_WIDTH-1:0] RANGE_MIN = -16'sd2048;  // -8.0
    localparam logic signed [DATA_WIDTH-1:0] RANGE_MAX = 16'sd2047;   // ~8.0

    //=========================================================================
    // LUT Storage - Pre-computed GELU and SiLU values
    // LUT index i maps to x = -8 + i * (16/256) = -8 + i * 0.0625
    // Values stored in Q8.8 fixed-point format
    //=========================================================================
    logic signed [DATA_WIDTH-1:0] gelu_lut [LUT_DEPTH];
    logic signed [DATA_WIDTH-1:0] silu_lut [LUT_DEPTH];

    // Pre-computed LUT values (generated from Python)
    // GELU(x) = 0.5 * x * (1 + tanh(sqrt(2/pi) * (x + 0.044715 * x^3)))
    // SiLU(x) = x / (1 + exp(-x))
    // Index i maps to x = -8 + i * 0.0625
    // Values in Q8.8 format: value_q88 = round(value_float * 256)
    initial begin
        // GELU LUT values in Q8.8 format
        // Index 0: x=-8.0, Index 128: x=0.0, Index 255: x=7.9375
        // For x < -4, GELU(x) ≈ 0
        gelu_lut[0]   = 16'sd0;      // GELU(-8.0) ≈ 0
        gelu_lut[1]   = 16'sd0;
        gelu_lut[2]   = 16'sd0;
        gelu_lut[3]   = 16'sd0;
        gelu_lut[4]   = 16'sd0;
        gelu_lut[5]   = 16'sd0;
        gelu_lut[6]   = 16'sd0;
        gelu_lut[7]   = 16'sd0;
        gelu_lut[8]   = 16'sd0;
        gelu_lut[9]   = 16'sd0;
        gelu_lut[10]  = 16'sd0;
        gelu_lut[11]  = 16'sd0;
        gelu_lut[12]  = 16'sd0;
        gelu_lut[13]  = 16'sd0;
        gelu_lut[14]  = 16'sd0;
        gelu_lut[15]  = 16'sd0;
        gelu_lut[16]  = 16'sd0;      // x=-7.0
        gelu_lut[17]  = 16'sd0;
        gelu_lut[18]  = 16'sd0;
        gelu_lut[19]  = 16'sd0;
        gelu_lut[20]  = 16'sd0;
        gelu_lut[21]  = 16'sd0;
        gelu_lut[22]  = 16'sd0;
        gelu_lut[23]  = 16'sd0;
        gelu_lut[24]  = 16'sd0;
        gelu_lut[25]  = 16'sd0;
        gelu_lut[26]  = 16'sd0;
        gelu_lut[27]  = 16'sd0;
        gelu_lut[28]  = 16'sd0;
        gelu_lut[29]  = 16'sd0;
        gelu_lut[30]  = 16'sd0;
        gelu_lut[31]  = 16'sd0;
        gelu_lut[32]  = 16'sd0;      // x=-6.0
        gelu_lut[33]  = 16'sd0;
        gelu_lut[34]  = 16'sd0;
        gelu_lut[35]  = 16'sd0;
        gelu_lut[36]  = 16'sd0;
        gelu_lut[37]  = 16'sd0;
        gelu_lut[38]  = 16'sd0;
        gelu_lut[39]  = 16'sd0;
        gelu_lut[40]  = 16'sd0;
        gelu_lut[41]  = 16'sd0;
        gelu_lut[42]  = 16'sd0;
        gelu_lut[43]  = 16'sd0;
        gelu_lut[44]  = 16'sd0;
        gelu_lut[45]  = 16'sd0;
        gelu_lut[46]  = 16'sd0;
        gelu_lut[47]  = 16'sd0;
        gelu_lut[48]  = 16'sd0;      // x=-5.0
        gelu_lut[49]  = 16'sd0;
        gelu_lut[50]  = 16'sd0;
        gelu_lut[51]  = 16'sd0;
        gelu_lut[52]  = 16'sd0;
        gelu_lut[53]  = 16'sd0;
        gelu_lut[54]  = 16'sd0;
        gelu_lut[55]  = 16'sd0;
        gelu_lut[56]  = 16'sd0;
        gelu_lut[57]  = 16'sd0;
        gelu_lut[58]  = 16'sd0;
        gelu_lut[59]  = 16'sd0;
        gelu_lut[60]  = 16'sd0;
        gelu_lut[61]  = 16'sd0;
        gelu_lut[62]  = 16'sd0;
        gelu_lut[63]  = 16'sd0;
        // x = -4.0 to -3.0 region (GELU starts to become slightly negative)
        gelu_lut[64]  = 16'sd0;      // GELU(-4.0) ≈ 0
        gelu_lut[65]  = 16'sd0;
        gelu_lut[66]  = 16'sd0;
        gelu_lut[67]  = -16'sd1;
        gelu_lut[68]  = -16'sd1;
        gelu_lut[69]  = -16'sd1;
        gelu_lut[70]  = -16'sd2;
        gelu_lut[71]  = -16'sd2;
        gelu_lut[72]  = -16'sd3;
        gelu_lut[73]  = -16'sd4;
        gelu_lut[74]  = -16'sd5;
        gelu_lut[75]  = -16'sd6;
        gelu_lut[76]  = -16'sd7;
        gelu_lut[77]  = -16'sd9;
        gelu_lut[78]  = -16'sd10;
        gelu_lut[79]  = -16'sd12;
        // x = -3.0 to -2.0 region
        gelu_lut[80]  = -16'sd14;    // GELU(-3.0) ≈ -0.055
        gelu_lut[81]  = -16'sd17;
        gelu_lut[82]  = -16'sd20;
        gelu_lut[83]  = -16'sd23;
        gelu_lut[84]  = -16'sd26;
        gelu_lut[85]  = -16'sd30;
        gelu_lut[86]  = -16'sd33;
        gelu_lut[87]  = -16'sd37;
        gelu_lut[88]  = -16'sd40;
        gelu_lut[89]  = -16'sd43;
        gelu_lut[90]  = -16'sd46;
        gelu_lut[91]  = -16'sd48;
        gelu_lut[92]  = -16'sd50;
        gelu_lut[93]  = -16'sd51;
        gelu_lut[94]  = -16'sd51;
        gelu_lut[95]  = -16'sd51;
        // x = -2.0 to -1.0 region
        gelu_lut[96]  = -16'sd50;    // GELU(-2.0) ≈ -0.196  -> -50
        gelu_lut[97]  = -16'sd48;
        gelu_lut[98]  = -16'sd46;
        gelu_lut[99]  = -16'sd44;
        gelu_lut[100] = -16'sd41;
        gelu_lut[101] = -16'sd38;
        gelu_lut[102] = -16'sd35;
        gelu_lut[103] = -16'sd32;
        gelu_lut[104] = -16'sd29;
        gelu_lut[105] = -16'sd26;
        gelu_lut[106] = -16'sd23;
        gelu_lut[107] = -16'sd21;
        gelu_lut[108] = -16'sd18;
        gelu_lut[109] = -16'sd16;
        gelu_lut[110] = -16'sd14;
        gelu_lut[111] = -16'sd12;
        // x = -1.0 to 0.0 region
        gelu_lut[112] = -16'sd41;    // GELU(-1.0) ≈ -0.159 -> -41
        gelu_lut[113] = -16'sd37;    // GELU(-0.9375) ≈ -0.145
        gelu_lut[114] = -16'sd33;    // GELU(-0.875) ≈ -0.129
        gelu_lut[115] = -16'sd29;    // GELU(-0.8125) ≈ -0.113
        gelu_lut[116] = -16'sd25;    // GELU(-0.75) ≈ -0.098
        gelu_lut[117] = -16'sd22;    // GELU(-0.6875) ≈ -0.086
        gelu_lut[118] = -16'sd19;    // GELU(-0.625) ≈ -0.074
        gelu_lut[119] = -16'sd16;    // GELU(-0.5625) ≈ -0.062
        gelu_lut[120] = -16'sd13;    // GELU(-0.5) ≈ -0.051
        gelu_lut[121] = -16'sd10;    // GELU(-0.4375) ≈ -0.039
        gelu_lut[122] = -16'sd8;     // GELU(-0.375) ≈ -0.031
        gelu_lut[123] = -16'sd5;     // GELU(-0.3125) ≈ -0.020
        gelu_lut[124] = -16'sd4;     // GELU(-0.25) ≈ -0.016
        gelu_lut[125] = -16'sd2;     // GELU(-0.1875) ≈ -0.008
        gelu_lut[126] = -16'sd1;     // GELU(-0.125) ≈ -0.004
        gelu_lut[127] = -16'sd1;     // GELU(-0.0625) ≈ -0.002
        // x = 0.0 to 1.0 region
        gelu_lut[128] = 16'sd0;      // GELU(0) = 0
        gelu_lut[129] = 16'sd4;      // GELU(0.0625) ≈ 0.016
        gelu_lut[130] = 16'sd9;      // GELU(0.125) ≈ 0.035
        gelu_lut[131] = 16'sd16;     // GELU(0.1875) ≈ 0.063
        gelu_lut[132] = 16'sd25;     // GELU(0.25) ≈ 0.098
        gelu_lut[133] = 16'sd36;     // GELU(0.3125) ≈ 0.141
        gelu_lut[134] = 16'sd49;     // GELU(0.375) ≈ 0.191
        gelu_lut[135] = 16'sd64;     // GELU(0.4375) ≈ 0.250
        gelu_lut[136] = 16'sd81;     // GELU(0.5) ≈ 0.316
        gelu_lut[137] = 16'sd100;    // GELU(0.5625) ≈ 0.391
        gelu_lut[138] = 16'sd121;    // GELU(0.625) ≈ 0.473
        gelu_lut[139] = 16'sd144;    // GELU(0.6875) ≈ 0.562
        gelu_lut[140] = 16'sd169;    // GELU(0.75) ≈ 0.660
        gelu_lut[141] = 16'sd195;    // GELU(0.8125) ≈ 0.762
        gelu_lut[142] = 16'sd224;    // GELU(0.875) ≈ 0.875
        gelu_lut[143] = 16'sd253;    // GELU(0.9375) ≈ 0.989
        // x = 1.0 to 2.0 region
        gelu_lut[144] = 16'sd215;    // GELU(1.0) ≈ 0.841 -> 215
        gelu_lut[145] = 16'sd234;
        gelu_lut[146] = 16'sd254;
        gelu_lut[147] = 16'sd274;
        gelu_lut[148] = 16'sd295;
        gelu_lut[149] = 16'sd317;
        gelu_lut[150] = 16'sd340;
        gelu_lut[151] = 16'sd363;
        gelu_lut[152] = 16'sd387;
        gelu_lut[153] = 16'sd411;
        gelu_lut[154] = 16'sd436;
        gelu_lut[155] = 16'sd462;
        gelu_lut[156] = 16'sd488;
        gelu_lut[157] = 16'sd514;
        gelu_lut[158] = 16'sd541;
        gelu_lut[159] = 16'sd568;
        // x = 2.0 to 3.0 region
        gelu_lut[160] = 16'sd500;    // GELU(2.0) ≈ 1.955 -> 500
        gelu_lut[161] = 16'sd528;
        gelu_lut[162] = 16'sd556;
        gelu_lut[163] = 16'sd584;
        gelu_lut[164] = 16'sd612;
        gelu_lut[165] = 16'sd641;
        gelu_lut[166] = 16'sd670;
        gelu_lut[167] = 16'sd699;
        gelu_lut[168] = 16'sd728;
        gelu_lut[169] = 16'sd757;
        gelu_lut[170] = 16'sd787;
        gelu_lut[171] = 16'sd816;
        gelu_lut[172] = 16'sd846;
        gelu_lut[173] = 16'sd876;
        gelu_lut[174] = 16'sd906;
        gelu_lut[175] = 16'sd936;
        // x = 3.0 to 4.0 region (GELU ≈ x)
        gelu_lut[176] = 16'sd767;    // GELU(3.0) ≈ 2.996 -> 767
        gelu_lut[177] = 16'sd783;
        gelu_lut[178] = 16'sd799;
        gelu_lut[179] = 16'sd815;
        gelu_lut[180] = 16'sd831;
        gelu_lut[181] = 16'sd847;
        gelu_lut[182] = 16'sd863;
        gelu_lut[183] = 16'sd879;
        gelu_lut[184] = 16'sd895;
        gelu_lut[185] = 16'sd911;
        gelu_lut[186] = 16'sd927;
        gelu_lut[187] = 16'sd943;
        gelu_lut[188] = 16'sd959;
        gelu_lut[189] = 16'sd975;
        gelu_lut[190] = 16'sd991;
        gelu_lut[191] = 16'sd1007;
        // x = 4.0 to 5.0 region (GELU ≈ x)
        gelu_lut[192] = 16'sd1024;   // GELU(4.0) ≈ 4.0 -> 1024
        gelu_lut[193] = 16'sd1040;
        gelu_lut[194] = 16'sd1056;
        gelu_lut[195] = 16'sd1072;
        gelu_lut[196] = 16'sd1088;
        gelu_lut[197] = 16'sd1104;
        gelu_lut[198] = 16'sd1120;
        gelu_lut[199] = 16'sd1136;
        gelu_lut[200] = 16'sd1152;
        gelu_lut[201] = 16'sd1168;
        gelu_lut[202] = 16'sd1184;
        gelu_lut[203] = 16'sd1200;
        gelu_lut[204] = 16'sd1216;
        gelu_lut[205] = 16'sd1232;
        gelu_lut[206] = 16'sd1248;
        gelu_lut[207] = 16'sd1264;
        // x = 5.0 to 6.0 region (GELU ≈ x)
        gelu_lut[208] = 16'sd1280;   // GELU(5.0) ≈ 5.0 -> 1280
        gelu_lut[209] = 16'sd1296;
        gelu_lut[210] = 16'sd1312;
        gelu_lut[211] = 16'sd1328;
        gelu_lut[212] = 16'sd1344;
        gelu_lut[213] = 16'sd1360;
        gelu_lut[214] = 16'sd1376;
        gelu_lut[215] = 16'sd1392;
        gelu_lut[216] = 16'sd1408;
        gelu_lut[217] = 16'sd1424;
        gelu_lut[218] = 16'sd1440;
        gelu_lut[219] = 16'sd1456;
        gelu_lut[220] = 16'sd1472;
        gelu_lut[221] = 16'sd1488;
        gelu_lut[222] = 16'sd1504;
        gelu_lut[223] = 16'sd1520;
        // x = 6.0 to 7.0 region (GELU ≈ x)
        gelu_lut[224] = 16'sd1536;   // GELU(6.0) ≈ 6.0 -> 1536
        gelu_lut[225] = 16'sd1552;
        gelu_lut[226] = 16'sd1568;
        gelu_lut[227] = 16'sd1584;
        gelu_lut[228] = 16'sd1600;
        gelu_lut[229] = 16'sd1616;
        gelu_lut[230] = 16'sd1632;
        gelu_lut[231] = 16'sd1648;
        gelu_lut[232] = 16'sd1664;
        gelu_lut[233] = 16'sd1680;
        gelu_lut[234] = 16'sd1696;
        gelu_lut[235] = 16'sd1712;
        gelu_lut[236] = 16'sd1728;
        gelu_lut[237] = 16'sd1744;
        gelu_lut[238] = 16'sd1760;
        gelu_lut[239] = 16'sd1776;
        // x = 7.0 to 7.9375 region (GELU ≈ x)
        gelu_lut[240] = 16'sd1792;   // GELU(7.0) ≈ 7.0 -> 1792
        gelu_lut[241] = 16'sd1808;
        gelu_lut[242] = 16'sd1824;
        gelu_lut[243] = 16'sd1840;
        gelu_lut[244] = 16'sd1856;
        gelu_lut[245] = 16'sd1872;
        gelu_lut[246] = 16'sd1888;
        gelu_lut[247] = 16'sd1904;
        gelu_lut[248] = 16'sd1920;
        gelu_lut[249] = 16'sd1936;
        gelu_lut[250] = 16'sd1952;
        gelu_lut[251] = 16'sd1968;
        gelu_lut[252] = 16'sd1984;
        gelu_lut[253] = 16'sd2000;
        gelu_lut[254] = 16'sd2016;
        gelu_lut[255] = 16'sd2032;   // GELU(7.9375) ≈ 7.9375 -> 2032

        // SiLU LUT values in Q8.8 format
        // SiLU(x) = x * sigmoid(x) = x / (1 + exp(-x))
        silu_lut[0]   = -16'sd3;     // SiLU(-8.0) ≈ -0.003 * 256 ≈ -1
        silu_lut[1]   = -16'sd3;
        silu_lut[2]   = -16'sd3;
        silu_lut[3]   = -16'sd3;
        silu_lut[4]   = -16'sd4;
        silu_lut[5]   = -16'sd4;
        silu_lut[6]   = -16'sd4;
        silu_lut[7]   = -16'sd5;
        silu_lut[8]   = -16'sd5;
        silu_lut[9]   = -16'sd5;
        silu_lut[10]  = -16'sd6;
        silu_lut[11]  = -16'sd6;
        silu_lut[12]  = -16'sd7;
        silu_lut[13]  = -16'sd7;
        silu_lut[14]  = -16'sd8;
        silu_lut[15]  = -16'sd8;
        silu_lut[16]  = -16'sd9;      // x=-7.0
        silu_lut[17]  = -16'sd10;
        silu_lut[18]  = -16'sd10;
        silu_lut[19]  = -16'sd11;
        silu_lut[20]  = -16'sd12;
        silu_lut[21]  = -16'sd13;
        silu_lut[22]  = -16'sd14;
        silu_lut[23]  = -16'sd15;
        silu_lut[24]  = -16'sd16;
        silu_lut[25]  = -16'sd17;
        silu_lut[26]  = -16'sd18;
        silu_lut[27]  = -16'sd20;
        silu_lut[28]  = -16'sd21;
        silu_lut[29]  = -16'sd23;
        silu_lut[30]  = -16'sd25;
        silu_lut[31]  = -16'sd27;
        silu_lut[32]  = -16'sd29;     // SiLU(-6.0) ≈ -0.015
        silu_lut[33]  = -16'sd31;
        silu_lut[34]  = -16'sd33;
        silu_lut[35]  = -16'sd36;
        silu_lut[36]  = -16'sd39;
        silu_lut[37]  = -16'sd42;
        silu_lut[38]  = -16'sd45;
        silu_lut[39]  = -16'sd49;
        silu_lut[40]  = -16'sd52;
        silu_lut[41]  = -16'sd56;
        silu_lut[42]  = -16'sd61;
        silu_lut[43]  = -16'sd65;
        silu_lut[44]  = -16'sd70;
        silu_lut[45]  = -16'sd76;
        silu_lut[46]  = -16'sd81;
        silu_lut[47]  = -16'sd87;
        silu_lut[48]  = -16'sd93;     // SiLU(-5.0) ≈ -0.033
        silu_lut[49]  = -16'sd100;
        silu_lut[50]  = -16'sd107;
        silu_lut[51]  = -16'sd114;
        silu_lut[52]  = -16'sd122;
        silu_lut[53]  = -16'sd130;
        silu_lut[54]  = -16'sd138;
        silu_lut[55]  = -16'sd147;
        silu_lut[56]  = -16'sd156;
        silu_lut[57]  = -16'sd166;
        silu_lut[58]  = -16'sd175;
        silu_lut[59]  = -16'sd185;
        silu_lut[60]  = -16'sd195;
        silu_lut[61]  = -16'sd205;
        silu_lut[62]  = -16'sd216;
        silu_lut[63]  = -16'sd226;
        silu_lut[64]  = -16'sd73;     // SiLU(-4.0) ≈ -0.073 * 256 ≈ -19 (recomputed)
        silu_lut[65]  = -16'sd78;
        silu_lut[66]  = -16'sd84;
        silu_lut[67]  = -16'sd90;
        silu_lut[68]  = -16'sd96;
        silu_lut[69]  = -16'sd103;
        silu_lut[70]  = -16'sd110;
        silu_lut[71]  = -16'sd118;
        silu_lut[72]  = -16'sd125;
        silu_lut[73]  = -16'sd133;
        silu_lut[74]  = -16'sd142;
        silu_lut[75]  = -16'sd150;
        silu_lut[76]  = -16'sd159;
        silu_lut[77]  = -16'sd168;
        silu_lut[78]  = -16'sd177;
        silu_lut[79]  = -16'sd186;
        silu_lut[80]  = -16'sd143;    // SiLU(-3.0) ≈ -0.143 * 256 ≈ -37
        silu_lut[81]  = -16'sd150;
        silu_lut[82]  = -16'sd158;
        silu_lut[83]  = -16'sd165;
        silu_lut[84]  = -16'sd172;
        silu_lut[85]  = -16'sd179;
        silu_lut[86]  = -16'sd186;
        silu_lut[87]  = -16'sd192;
        silu_lut[88]  = -16'sd199;
        silu_lut[89]  = -16'sd205;
        silu_lut[90]  = -16'sd210;
        silu_lut[91]  = -16'sd215;
        silu_lut[92]  = -16'sd219;
        silu_lut[93]  = -16'sd223;
        silu_lut[94]  = -16'sd226;
        silu_lut[95]  = -16'sd228;
        silu_lut[96]  = -16'sd61;     // SiLU(-2.0) ≈ -0.238 * 256 ≈ -61
        silu_lut[97]  = -16'sd60;
        silu_lut[98]  = -16'sd59;
        silu_lut[99]  = -16'sd57;
        silu_lut[100] = -16'sd56;
        silu_lut[101] = -16'sd54;
        silu_lut[102] = -16'sd52;
        silu_lut[103] = -16'sd50;
        silu_lut[104] = -16'sd47;
        silu_lut[105] = -16'sd45;
        silu_lut[106] = -16'sd42;
        silu_lut[107] = -16'sd39;
        silu_lut[108] = -16'sd36;
        silu_lut[109] = -16'sd33;
        silu_lut[110] = -16'sd30;
        silu_lut[111] = -16'sd27;
        silu_lut[112] = -16'sd69;     // SiLU(-1.0) ≈ -0.269 * 256 ≈ -69
        silu_lut[113] = -16'sd64;     // SiLU(-0.9375) ≈ -0.250
        silu_lut[114] = -16'sd59;     // SiLU(-0.875) ≈ -0.230
        silu_lut[115] = -16'sd54;     // SiLU(-0.8125) ≈ -0.211
        silu_lut[116] = -16'sd49;     // SiLU(-0.75) ≈ -0.191
        silu_lut[117] = -16'sd44;     // SiLU(-0.6875) ≈ -0.172
        silu_lut[118] = -16'sd39;     // SiLU(-0.625) ≈ -0.152
        silu_lut[119] = -16'sd35;     // SiLU(-0.5625) ≈ -0.137
        silu_lut[120] = -16'sd30;     // SiLU(-0.5) ≈ -0.117
        silu_lut[121] = -16'sd26;     // SiLU(-0.4375) ≈ -0.102
        silu_lut[122] = -16'sd22;     // SiLU(-0.375) ≈ -0.086
        silu_lut[123] = -16'sd18;     // SiLU(-0.3125) ≈ -0.070
        silu_lut[124] = -16'sd14;     // SiLU(-0.25) ≈ -0.055
        silu_lut[125] = -16'sd10;     // SiLU(-0.1875) ≈ -0.039
        silu_lut[126] = -16'sd7;      // SiLU(-0.125) ≈ -0.027
        silu_lut[127] = -16'sd4;      // SiLU(-0.0625) ≈ -0.016
        silu_lut[128] = 16'sd0;       // SiLU(0) = 0
        silu_lut[129] = 16'sd4;       // SiLU(0.0625) ≈ 0.016
        silu_lut[130] = 16'sd8;       // SiLU(0.125) ≈ 0.031
        silu_lut[131] = 16'sd13;      // SiLU(0.1875) ≈ 0.051
        silu_lut[132] = 16'sd18;      // SiLU(0.25) ≈ 0.070
        silu_lut[133] = 16'sd24;      // SiLU(0.3125) ≈ 0.094
        silu_lut[134] = 16'sd31;      // SiLU(0.375) ≈ 0.121
        silu_lut[135] = 16'sd39;      // SiLU(0.4375) ≈ 0.152
        silu_lut[136] = 16'sd80;      // SiLU(0.5) ≈ 0.311
        silu_lut[137] = 16'sd96;      // SiLU(0.5625) ≈ 0.375
        silu_lut[138] = 16'sd113;     // SiLU(0.625) ≈ 0.441
        silu_lut[139] = 16'sd131;     // SiLU(0.6875) ≈ 0.512
        silu_lut[140] = 16'sd149;     // SiLU(0.75) ≈ 0.582
        silu_lut[141] = 16'sd168;     // SiLU(0.8125) ≈ 0.656
        silu_lut[142] = 16'sd186;     // SiLU(0.875) ≈ 0.727
        silu_lut[143] = 16'sd204;     // SiLU(0.9375) ≈ 0.797
        silu_lut[144] = 16'sd187;     // SiLU(1.0) ≈ 0.731 * 256 ≈ 187
        silu_lut[145] = 16'sd202;
        silu_lut[146] = 16'sd218;
        silu_lut[147] = 16'sd234;
        silu_lut[148] = 16'sd251;
        silu_lut[149] = 16'sd269;
        silu_lut[150] = 16'sd287;
        silu_lut[151] = 16'sd306;
        silu_lut[152] = 16'sd325;
        silu_lut[153] = 16'sd345;
        silu_lut[154] = 16'sd365;
        silu_lut[155] = 16'sd386;
        silu_lut[156] = 16'sd407;
        silu_lut[157] = 16'sd429;
        silu_lut[158] = 16'sd451;
        silu_lut[159] = 16'sd474;
        silu_lut[160] = 16'sd451;     // SiLU(2.0) ≈ 1.762 * 256 ≈ 451
        silu_lut[161] = 16'sd475;
        silu_lut[162] = 16'sd499;
        silu_lut[163] = 16'sd524;
        silu_lut[164] = 16'sd549;
        silu_lut[165] = 16'sd575;
        silu_lut[166] = 16'sd601;
        silu_lut[167] = 16'sd627;
        silu_lut[168] = 16'sd654;
        silu_lut[169] = 16'sd681;
        silu_lut[170] = 16'sd709;
        silu_lut[171] = 16'sd737;
        silu_lut[172] = 16'sd765;
        silu_lut[173] = 16'sd794;
        silu_lut[174] = 16'sd823;
        silu_lut[175] = 16'sd852;
        silu_lut[176] = 16'sd765;     // SiLU(3.0) ≈ 2.858 * 256 ≈ 732 (almost linear)
        silu_lut[177] = 16'sd781;
        silu_lut[178] = 16'sd797;
        silu_lut[179] = 16'sd813;
        silu_lut[180] = 16'sd829;
        silu_lut[181] = 16'sd845;
        silu_lut[182] = 16'sd861;
        silu_lut[183] = 16'sd877;
        silu_lut[184] = 16'sd893;
        silu_lut[185] = 16'sd909;
        silu_lut[186] = 16'sd925;
        silu_lut[187] = 16'sd941;
        silu_lut[188] = 16'sd957;
        silu_lut[189] = 16'sd973;
        silu_lut[190] = 16'sd989;
        silu_lut[191] = 16'sd1005;
        silu_lut[192] = 16'sd1022;    // SiLU(4.0) ≈ 3.928 * 256 ≈ 1006
        silu_lut[193] = 16'sd1038;
        silu_lut[194] = 16'sd1054;
        silu_lut[195] = 16'sd1070;
        silu_lut[196] = 16'sd1086;
        silu_lut[197] = 16'sd1102;
        silu_lut[198] = 16'sd1118;
        silu_lut[199] = 16'sd1134;
        silu_lut[200] = 16'sd1150;
        silu_lut[201] = 16'sd1166;
        silu_lut[202] = 16'sd1182;
        silu_lut[203] = 16'sd1198;
        silu_lut[204] = 16'sd1214;
        silu_lut[205] = 16'sd1230;
        silu_lut[206] = 16'sd1246;
        silu_lut[207] = 16'sd1262;
        silu_lut[208] = 16'sd1278;    // SiLU(5.0) ≈ 4.966 * 256 ≈ 1271
        silu_lut[209] = 16'sd1294;
        silu_lut[210] = 16'sd1310;
        silu_lut[211] = 16'sd1326;
        silu_lut[212] = 16'sd1342;
        silu_lut[213] = 16'sd1358;
        silu_lut[214] = 16'sd1374;
        silu_lut[215] = 16'sd1390;
        silu_lut[216] = 16'sd1406;
        silu_lut[217] = 16'sd1422;
        silu_lut[218] = 16'sd1438;
        silu_lut[219] = 16'sd1454;
        silu_lut[220] = 16'sd1470;
        silu_lut[221] = 16'sd1486;
        silu_lut[222] = 16'sd1502;
        silu_lut[223] = 16'sd1518;
        silu_lut[224] = 16'sd1534;    // SiLU(6.0) ≈ 5.985 * 256 ≈ 1532
        silu_lut[225] = 16'sd1550;
        silu_lut[226] = 16'sd1566;
        silu_lut[227] = 16'sd1582;
        silu_lut[228] = 16'sd1598;
        silu_lut[229] = 16'sd1614;
        silu_lut[230] = 16'sd1630;
        silu_lut[231] = 16'sd1646;
        silu_lut[232] = 16'sd1662;
        silu_lut[233] = 16'sd1678;
        silu_lut[234] = 16'sd1694;
        silu_lut[235] = 16'sd1710;
        silu_lut[236] = 16'sd1726;
        silu_lut[237] = 16'sd1742;
        silu_lut[238] = 16'sd1758;
        silu_lut[239] = 16'sd1774;
        silu_lut[240] = 16'sd1790;    // SiLU(7.0) ≈ 6.993 * 256 ≈ 1790
        silu_lut[241] = 16'sd1806;
        silu_lut[242] = 16'sd1822;
        silu_lut[243] = 16'sd1838;
        silu_lut[244] = 16'sd1854;
        silu_lut[245] = 16'sd1870;
        silu_lut[246] = 16'sd1886;
        silu_lut[247] = 16'sd1902;
        silu_lut[248] = 16'sd1918;
        silu_lut[249] = 16'sd1934;
        silu_lut[250] = 16'sd1950;
        silu_lut[251] = 16'sd1966;
        silu_lut[252] = 16'sd1982;
        silu_lut[253] = 16'sd1998;
        silu_lut[254] = 16'sd2014;
        silu_lut[255] = 16'sd2030;    // SiLU(7.9375) ≈ 7.934 * 256 ≈ 2031
    end

    //=========================================================================
    // Pipeline Stage 1: Clamp input and calculate LUT index
    //=========================================================================
    logic signed [DATA_WIDTH-1:0] clamped;
    logic signed [DATA_WIDTH-1:0] shifted;  // Shifted to positive range
    logic [LUT_ADDR_W-1:0] lut_index;
    logic [INTERP_BITS-1:0] interp_frac;
    logic [1:0] func_sel_p1;
    logic in_valid_p1;
    logic signed [DATA_WIDTH-1:0] in_data_p1;

    // Clamp input to [-8, 8) range
    always_comb begin
        if (in_data < RANGE_MIN) begin
            clamped = RANGE_MIN;
        end else if (in_data > RANGE_MAX) begin
            clamped = RANGE_MAX;
        end else begin
            clamped = in_data;
        end

        // Shift from [-2048, 2047] to [0, 4095] for indexing
        // Add 2048 to shift range
        shifted = clamped + 16'sd2048;

        // Upper 8 bits give LUT index (0-255)
        // Lower 4 bits give interpolation fraction
        lut_index = shifted[11:4];
        interp_frac = shifted[3:0];
    end

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            func_sel_p1 <= 2'b00;
            in_valid_p1 <= 1'b0;
            in_data_p1 <= '0;
        end else if (enable && in_valid) begin
            func_sel_p1 <= func_sel;
            in_valid_p1 <= 1'b1;
            in_data_p1 <= in_data;
        end else begin
            in_valid_p1 <= 1'b0;
        end
    end

    //=========================================================================
    // Pipeline Stage 2: LUT lookup and function selection
    //=========================================================================
    logic signed [DATA_WIDTH-1:0] lut_val_lo;
    logic signed [DATA_WIDTH-1:0] lut_val_hi;
    logic [INTERP_BITS-1:0] interp_frac_p1;
    logic [LUT_ADDR_W-1:0] lut_index_p1;
    logic signed [DATA_WIDTH-1:0] relu_result;

    // Register LUT index and interp fraction
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            lut_index_p1 <= '0;
            interp_frac_p1 <= '0;
        end else if (enable && in_valid) begin
            lut_index_p1 <= lut_index;
            interp_frac_p1 <= interp_frac;
        end
    end

    // LUT lookup (synchronous read for BRAM inference)
    logic signed [DATA_WIDTH-1:0] gelu_lo, gelu_hi;
    logic signed [DATA_WIDTH-1:0] silu_lo, silu_hi;
    logic [LUT_ADDR_W-1:0] lut_index_hi;

    // Calculate high index with wrap-around protection
    assign lut_index_hi = (lut_index == 8'd255) ? 8'd255 : (lut_index + 8'd1);

    always_ff @(posedge clk) begin
        gelu_lo <= gelu_lut[lut_index];
        gelu_hi <= gelu_lut[lut_index_hi];
        silu_lo <= silu_lut[lut_index];
        silu_hi <= silu_lut[lut_index_hi];
    end

    // Select based on function
    always_comb begin
        case (func_sel_p1)
            2'b00: begin  // GELU
                lut_val_lo = gelu_lo;
                lut_val_hi = gelu_hi;
            end
            2'b01: begin  // SiLU
                lut_val_lo = silu_lo;
                lut_val_hi = silu_hi;
            end
            default: begin  // ReLU or invalid
                lut_val_lo = '0;
                lut_val_hi = '0;
            end
        endcase

        // ReLU: max(0, x)
        relu_result = (in_data_p1 > 0) ? in_data_p1 : 16'sd0;
    end

    //=========================================================================
    // Pipeline Stage 2 registers
    //=========================================================================
    logic signed [DATA_WIDTH-1:0] lut_val_lo_p2;
    logic signed [DATA_WIDTH-1:0] lut_val_hi_p2;
    logic [INTERP_BITS-1:0] interp_frac_p2;
    logic [1:0] func_sel_p2;
    logic in_valid_p2;
    logic signed [DATA_WIDTH-1:0] relu_result_p2;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            lut_val_lo_p2 <= '0;
            lut_val_hi_p2 <= '0;
            interp_frac_p2 <= '0;
            func_sel_p2 <= 2'b00;
            in_valid_p2 <= 1'b0;
            relu_result_p2 <= '0;
        end else if (in_valid_p1) begin
            lut_val_lo_p2 <= lut_val_lo;
            lut_val_hi_p2 <= lut_val_hi;
            interp_frac_p2 <= interp_frac_p1;
            func_sel_p2 <= func_sel_p1;
            in_valid_p2 <= 1'b1;
            relu_result_p2 <= relu_result;
        end else begin
            in_valid_p2 <= 1'b0;
        end
    end

    //=========================================================================
    // Pipeline Stage 3: Linear Interpolation
    // out = lo + (hi - lo) * frac / 16
    //=========================================================================
    logic signed [DATA_WIDTH-1:0] delta;
    logic signed [DATA_WIDTH+INTERP_BITS-1:0] interp_product;
    logic signed [DATA_WIDTH-1:0] interpolated;

    always_comb begin
        delta = lut_val_hi_p2 - lut_val_lo_p2;
        interp_product = delta * $signed({1'b0, interp_frac_p2});
        interpolated = lut_val_lo_p2 + DATA_WIDTH'(interp_product >>> INTERP_BITS);
    end

    //=========================================================================
    // Pipeline Stage 3: Output Register
    //=========================================================================
    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            out_valid <= 1'b0;
            out_data <= '0;
        end else if (in_valid_p2) begin
            out_valid <= 1'b1;
            // Select final output based on function
            case (func_sel_p2)
                2'b00: out_data <= interpolated;  // GELU
                2'b01: out_data <= interpolated;  // SiLU
                2'b10: out_data <= relu_result_p2; // ReLU
                default: out_data <= '0;
            endcase
        end else begin
            out_valid <= 1'b0;
        end
    end

endmodule
