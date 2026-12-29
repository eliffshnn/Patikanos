# Route photos

Each route has one photo (R10 has none yet: no suitable free photo of Değirmendere was found) on its detail screen, with a credit line under it (place · author · license · Wikimedia Commons).

- **List and credits:** `assets/routes/photos.json` (route id, file, caption, author, license, Commons page)
- **Images:** `assets/routes/R01.jpg` … `R24.jpg` (no `R10.jpg`), 960 px wide
- **Source:** Wikimedia Commons only, CC BY or CC BY-SA licenses. Photos from Wikiloc are not used: they belong to their authors and need permission.
- **Credits in the app:** under each photo, and all together in the app's license list (`LicenseRegistry`, entry "Rota fotoğrafları").

Download the images (Windows, from the repo root):

```powershell
powershell -ExecutionPolicy Bypass -File tool\download_route_photos.ps1
```

Existing files are skipped. To change a photo, edit its entry in `photos.json` (Commons file name, author, license), delete the old `.jpg` and run the script again. A route without a `.jpg` simply shows no photo.
