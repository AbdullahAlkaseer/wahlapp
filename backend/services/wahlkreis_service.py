import geopandas as gpd
from shapely.geometry import Point


class WahlkreisService:

    def __init__(self, shapefile_path):

        self.wahlkreise = gpd.read_file(
            shapefile_path
        )

        if self.wahlkreise.crs is None:
            raise ValueError(
                "Die Wahlkreis-Geodaten haben "
                "kein Koordinatensystem."
            )

        if self.wahlkreise.crs.to_epsg() != 4326:

            self.wahlkreise = (
                self.wahlkreise.to_crs(
                    epsg=4326
                )
            )

        print("Koordinatensystem:")
        print(self.wahlkreise.crs)

        print("Spalten:")
        print(self.wahlkreise.columns)


    # ==========================================
    # WAHLKREIS ÜBER KOORDINATEN
    # ==========================================

    def find_wahlkreis(
        self,
        latitude,
        longitude,
    ):

        punkt = Point(
            longitude,
            latitude,
        )

        treffer = self.wahlkreise[
            self.wahlkreise.geometry.covers(
                punkt
            )
        ]

        if treffer.empty:
            return None

        wahlkreis = treffer.iloc[0]

        return {
            "nummer":
                int(
                    wahlkreis["WKR_NR"]
                ),

            "name":
                wahlkreis["WKR_NAME"],

            "bundesland":
                wahlkreis["LAND_NAME"],
        }


    # ==========================================
    # WAHLKREIS ÜBER NUMMER
    # ==========================================

    def get_wahlkreis_by_nummer(
        self,
        wahlkreis_nummer,
    ):

        try:
            nummer = int(
                wahlkreis_nummer
            )

        except (
            TypeError,
            ValueError,
        ):
            return None

        nummern = (
            self.wahlkreise[
                "WKR_NR"
            ].astype(int)
        )

        treffer = self.wahlkreise[
            nummern == nummer
        ]

        if treffer.empty:
            return None

        wahlkreis = treffer.iloc[0]

        return {
            "nummer":
                int(
                    wahlkreis["WKR_NR"]
                ),

            "name":
                wahlkreis["WKR_NAME"],

            "bundesland":
                wahlkreis["LAND_NAME"],
        }