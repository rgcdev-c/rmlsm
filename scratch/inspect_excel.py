import openpyxl

try:
    wb = openpyxl.load_workbook(filename="GRADESHEET TEMPLATE.xlsx", read_only=True)
    print("Sheet names:", wb.sheetnames)
    for name in wb.sheetnames:
        sheet = wb[name]
        print(f"\n--- Sheet: {name} ---")
        # Print first 5 rows
        for row in list(sheet.iter_rows(values_only=True))[:10]:
            if any(row):
                print(row[:15])
except Exception as e:
    print("Error reading excel:", e)
