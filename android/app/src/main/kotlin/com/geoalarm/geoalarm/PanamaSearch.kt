package com.geoalarm.geoalarm

import android.content.Context
import android.location.Address
import android.location.Geocoder
import android.location.Location
import java.util.Locale

internal class PanamaSearch(context: Context) {
    private val geocoder = Geocoder(context, Locale.forLanguageTag("es-PA"))

    @Suppress("DEPRECATION")
    fun find(query: String, latitude: Double?, longitude: Double?): List<Map<String, Any>> {
        val near = latitude != null && longitude != null && inPanamaBounds(latitude, longitude)
        val south = if (near) (latitude!! - .45).coerceAtLeast(7.0) else 7.0
        val west = if (near) (longitude!! - .45).coerceAtLeast(-83.1) else -83.1
        val north = if (near) (latitude!! + .45).coerceAtMost(10.0) else 10.0
        val east = if (near) (longitude!! + .45).coerceAtMost(-77.0) else -77.0
        val local = geocoder.getFromLocationName(query, 12, south, west, north, east).orEmpty()
            .filter(::isPanamaAddress)
        val nationwide = if (local.size < 5) {
            runCatching {
                geocoder.getFromLocationName("$query, Panamá", 12, 7.0, -83.1, 10.0, -77.0)
                    .orEmpty().filter(::isPanamaAddress)
            }.getOrDefault(emptyList())
        } else emptyList()

        return rankPanamaAddresses(local + nationwide, latitude, longitude)
            .map {
                mapOf(
                    "name" to (it.featureName?.takeUnless { name -> name.all(Char::isDigit) } ?: query),
                    "address" to (it.getAddressLine(0) ?: it.locality ?: "Panamá"),
                    "latitude" to it.latitude,
                    "longitude" to it.longitude
                )
            }
    }

}

internal fun isPanamaAddress(address: Address): Boolean =
    address.hasLatitude() && address.hasLongitude() &&
        inPanamaBounds(address.latitude, address.longitude) &&
        (address.countryCode.isNullOrBlank() || address.countryCode.equals("PA", ignoreCase = true))

internal fun rankPanamaAddresses(addresses: List<Address>, latitude: Double?, longitude: Double?): List<Address> {
    val local = addresses.filter(::isPanamaAddress)
        .distinctBy { (it.latitude * 10000).toInt() to (it.longitude * 10000).toInt() }
    if (latitude == null || longitude == null || !inPanamaBounds(latitude, longitude)) return local.take(8)
    return local.sortedBy {
        val result = FloatArray(1)
        Location.distanceBetween(latitude, longitude, it.latitude, it.longitude, result)
        result[0]
    }.take(8)
}

private fun inPanamaBounds(lat: Double, lon: Double) = lat in 7.0..10.0 && lon in -83.1..-77.0
