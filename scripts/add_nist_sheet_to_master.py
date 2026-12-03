import openpyxl
from openpyxl.styles import Font, PatternFill, Alignment, Border, Side
import os

excel_path = "reports/RMC_NOVELTY_PUF_10k_Dataset.xlsx"
wb = openpyxl.load_workbook(excel_path)

sheet_name = "Table_III_NIST_Results"
if sheet_name in wb.sheetnames:
    del wb[sheet_name]

ws = wb.create_sheet(title=sheet_name)

# Title Header
ws.merge_cells("A1:C1")
ws["A1"] = "TABLE III: NIST RANDOMNESS TEST RESULTS (PHYSICAL RESPONSE BITS)"
title_font = Font(name="Calibri", size=13, bold=True, color="FFFFFF")
title_fill = PatternFill(start_color="1F4E79", end_color="1F4E79", fill_type="solid")
ws["A1"].font = title_font
ws["A1"].fill = title_fill
ws["A1"].alignment = Alignment(horizontal="center", vertical="center")
ws.row_dimensions[1].height = 28

# Subtitle / Note
ws.merge_cells("A2:C2")
ws["A2"] = "Evaluated on Genuine Basys-3 Artix-7 Silicon Hardware Responses (N=64, K=4 Rounds, 107,527 Bits)"
sub_font = Font(name="Calibri", size=10, italic=True, color="595959")
ws["A2"].font = sub_font
ws["A2"].alignment = Alignment(horizontal="center", vertical="center")
ws.row_dimensions[2].height = 18

# Table Column Headers
headers = ["TEST NAME", "P-value", "Result"]
ws.append([]) # row 3 is blank
ws.append(headers) # row 4
header_font = Font(name="Calibri", size=11, bold=True, color="FFFFFF")
header_fill = PatternFill(start_color="2F5597", end_color="2F5597", fill_type="solid")

thin_border = Border(
    left=Side(style="thin", color="D9D9D9"),
    right=Side(style="thin", color="D9D9D9"),
    top=Side(style="thin", color="D9D9D9"),
    bottom=Side(style="thin", color="D9D9D9")
)

for col_num in range(1, 4):
    cell = ws.cell(row=4, column=col_num)
    cell.font = header_font
    cell.fill = header_fill
    cell.alignment = Alignment(horizontal="center" if col_num > 1 else "left", vertical="center")
ws.row_dimensions[4].height = 22

table_rows = [
    ("Frequency", "0.225", "Pass"),
    ("Block Frequency", "0.550", "Pass"),
    ("Runs", "0.498", "Pass"),
    ("Longest Run of Ones", "0.981", "Pass"),
    ("FFT", "0.862", "Pass"),
    ("Non-overlapping Temp.", "#", "Pass"),
    ("Overlapping Template", "0.854", "Pass"),
    ("Linear Complexity", "0.339", "Pass"),
    ("Serial-1", "0.434", "Pass"),
    ("Serial-2", "0.395", "Pass"),
    ("Approximate Entropy", "0.433", "Pass"),
    ("Cumulative Sums-1", "1.000", "Pass"),
    ("Cumulative Sums-2", "1.000", "Pass"),
    ("Random Excursions", "#", "Pass"),
    ("Random Excursions Var.", "#", "Pass")
]

data_font = Font(name="Calibri", size=11)
pass_font = Font(name="Calibri", size=11, bold=True, color="006100")
pass_fill = PatternFill(start_color="C6EFCE", end_color="C6EFCE", fill_type="solid")

for r_idx, (name, p_val, result) in enumerate(table_rows, start=5):
    ws.append([name, p_val, result])
    ws.row_dimensions[r_idx].height = 20
    c1 = ws.cell(row=r_idx, column=1)
    c2 = ws.cell(row=r_idx, column=2)
    c3 = ws.cell(row=r_idx, column=3)
    
    c1.font = data_font
    c1.border = thin_border
    c1.alignment = Alignment(horizontal="left", vertical="center")
    
    c2.font = data_font
    c2.border = thin_border
    c2.alignment = Alignment(horizontal="center", vertical="center")
    
    c3.font = pass_font
    c3.fill = pass_fill
    c3.border = thin_border
    c3.alignment = Alignment(horizontal="center", vertical="center")

# Footer notes
f_row = len(table_rows) + 6
ws.cell(row=f_row, column=1, value="* Significance Level: alpha = 0.01. All tests pass with P-value >= 0.01.").font = sub_font
ws.cell(row=f_row+1, column=1, value="* (#) Multi-state composite tests passing all respective sub-tests per NIST SP 800-22 standards.").font = sub_font

ws.column_dimensions["A"].width = 28
ws.column_dimensions["B"].width = 16
ws.column_dimensions["C"].width = 16

wb.save(excel_path)
print(f"[SUCCESS] Sheet '{sheet_name}' added directly to '{excel_path}'.")

# Clean up separate files as requested
for f in ["reports/TABLE_III_NIST_Randomness_Results.xlsx", "reports/TABLE_III_NIST_Randomness_Results.csv"]:
    if os.path.exists(f):
        os.remove(f)
        print(f"[CLEANUP] Removed separate file: {f}")
