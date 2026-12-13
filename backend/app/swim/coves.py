"""Muğla'daki yüzme koyları.

lat/lon: koyun kıyısı (hava durumu buradan). sea_lat/sea_lon: biraz açığı;
Open-Meteo deniz verisi kara hücrelerinde boş döndüğü için deniz verisi buradan istenir.
Koordinatlar yaklaşıktır; haritada kontrol edilmeli.
"""

COVES = [
    {"id": "oludeniz", "name": "Ölüdeniz", "district": "Fethiye",
     "lat": 36.549, "lon": 29.118, "sea_lat": 36.53, "sea_lon": 29.09, "sandy": True},
    {"id": "kelebekler", "name": "Kelebekler Vadisi", "district": "Fethiye",
     "lat": 36.525, "lon": 29.103, "sea_lat": 36.52, "sea_lon": 29.08, "sandy": False},
    {"id": "kabak", "name": "Kabak Koyu", "district": "Fethiye",
     "lat": 36.461, "lon": 29.124, "sea_lat": 36.45, "sea_lon": 29.10, "sandy": True},
    {"id": "calis", "name": "Çalış Plajı", "district": "Fethiye",
     "lat": 36.663, "lon": 29.105, "sea_lat": 36.67, "sea_lon": 29.07, "sandy": True},
    {"id": "sarsala", "name": "Sarsala Koyu", "district": "Dalaman",
     "lat": 36.676, "lon": 28.918, "sea_lat": 36.66, "sea_lon": 28.93, "sandy": False},
    {"id": "iztuzu", "name": "İztuzu Plajı", "district": "Ortaca",
     "lat": 36.783, "lon": 28.623, "sea_lat": 36.76, "sea_lon": 28.62, "sandy": True},
    {"id": "turunc", "name": "Turunç", "district": "Marmaris",
     "lat": 36.776, "lon": 28.250, "sea_lat": 36.76, "sea_lon": 28.25, "sandy": True},
    {"id": "kumlubuk", "name": "Kumlubük", "district": "Marmaris",
     "lat": 36.769, "lon": 28.211, "sea_lat": 36.75, "sea_lon": 28.21, "sandy": True},
    {"id": "ciftlik", "name": "Çiftlik Koyu", "district": "Marmaris",
     "lat": 36.718, "lon": 28.245, "sea_lat": 36.70, "sea_lon": 28.24, "sandy": True},
    {"id": "selimiye", "name": "Selimiye", "district": "Marmaris",
     "lat": 36.709, "lon": 28.088, "sea_lat": 36.70, "sea_lon": 28.08, "sandy": False},
    {"id": "akyaka", "name": "Akyaka", "district": "Ula",
     "lat": 37.054, "lon": 28.326, "sea_lat": 37.03, "sea_lon": 28.30, "sandy": True},
    {"id": "palamutbuku", "name": "Palamutbükü", "district": "Datça",
     "lat": 36.671, "lon": 27.501, "sea_lat": 36.66, "sea_lon": 27.50, "sandy": False},
    {"id": "kargi", "name": "Kargı Koyu", "district": "Datça",
     "lat": 36.729, "lon": 27.691, "sea_lat": 36.72, "sea_lon": 27.69, "sandy": True},
    {"id": "bitez", "name": "Bitez", "district": "Bodrum",
     "lat": 37.034, "lon": 27.391, "sea_lat": 37.02, "sea_lon": 27.39, "sandy": True},
    {"id": "gumusluk", "name": "Gümüşlük", "district": "Bodrum",
     "lat": 37.054, "lon": 27.236, "sea_lat": 37.05, "sea_lon": 27.21, "sandy": True},
]

BY_ID = {c["id"]: c for c in COVES}
