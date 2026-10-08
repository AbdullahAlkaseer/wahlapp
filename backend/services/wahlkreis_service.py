import geopandas as gpd
from shapely.geometry import Point


class WahlkreisService:

    def __init__(self, shapefile_path):
        self.wahlkreise = gpd.read_file(shapefile_path)

        print("Koordinatensystem:")
        print(self.wahlkreise.crs)

        print("Spalten:")
        print(self.wahlkreise.columns)

    def find_wahlkreis(self, latitude, longitude):
        punkt = Point(longitude, latitude)

        treffer = self.wahlkreise[
            self.wahlkreise.contains(punkt)
        ]

        if treffer.empty:
            return None

        wahlkreis = treffer.iloc[0]

        return {
            "nummer": int(wahlkreis["WKR_NR"]),
            "name": wahlkreis["WKR_NAME"],
        }