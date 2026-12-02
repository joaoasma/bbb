module mem (
  input  logic        clk,
  input  logic [ 3:0] we,   // byte write enables
  input  logic [31:0] a, wd,
  output logic [31:0] rd,
  input  logic [31:0] va,
  output logic [31:0] vd);

  logic  [31:0] RAM [0:255];

  // initialize memory with instructions and data
  initial
    $readmemh("riscv.hex", RAM);

  // regular port (read/write)
  always_ff @(posedge clk)
  begin
    if (we[0]) RAM[a[31:2]][ 7: 0] <= wd[ 7: 0];
    if (we[1]) RAM[a[31:2]][15: 8] <= wd[15: 8];
    if (we[2]) RAM[a[31:2]][23:16] <= wd[23:16];
    if (we[3]) RAM[a[31:2]][31:24] <= wd[31:24];
    rd <= RAM[a[31:2]];
  end

  // video port (read only)
  always_ff @(posedge clk)
    vd <= RAM[va[31:2]];
endmodule