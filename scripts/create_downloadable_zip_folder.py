import os
import zipfile
from datetime import datetime
from pathlib import Path

def create_downloadable_zip():
    """
    Create a zip file containing all files from data/tidy directory
    and save it to product/export directory.
    """
    
    # Define paths
    script_dir = Path(__file__).parent
    project_root = script_dir.parent
    tidy_dir = project_root / "data" / "tidy"
    export_dir = project_root / "product" / "export"
    
    # Create export directory if it doesn't exist
    export_dir.mkdir(parents=True, exist_ok=True)
    
    # Create zip filename with timestamp
    timestamp = datetime.now().strftime("%Y%m%d_%H%M%S")
    zip_filename = f"geo_jurisdiction_data_{timestamp}.zip"
    zip_path = export_dir / zip_filename
    
    # Check if tidy directory exists
    if not tidy_dir.exists():
        print(f"Error: Directory '{tidy_dir}' does not exist!")
        return
    
    # Get all files in tidy directory
    files_to_zip = list(tidy_dir.glob("*"))
    files_to_zip = [f for f in files_to_zip if f.is_file()]
    
    if not files_to_zip:
        print(f"No files found in '{tidy_dir}'")
        return
    
    print(f"Creating zip file: {zip_path}")
    print(f"Found {len(files_to_zip)} files to zip:")
    
    # Create the zip file
    try:
        with zipfile.ZipFile(zip_path, 'w', zipfile.ZIP_DEFLATED) as zipf:
            for file_path in files_to_zip:
                # Add file to zip with just the filename (not full path)
                arcname = file_path.name
                zipf.write(file_path, arcname)
                print(f"  Added: {file_path.name}")
        
        print(f"\nZip file created successfully: {zip_path}")
        print(f"Zip file size: {zip_path.stat().st_size / (1024*1024):.2f} MB")
        
    except Exception as e:
        print(f"Error creating zip file: {e}")

if __name__ == "__main__":
    create_downloadable_zip()