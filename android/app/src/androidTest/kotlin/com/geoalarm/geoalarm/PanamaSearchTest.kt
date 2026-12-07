package com.geoalarm.geoalarm

import android.location.Address
import java.util.Locale
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class PanamaSearchTest {
    private fun address(lat: Double, lon: Double, country: String) = Address(Locale.forLanguageTag("es-PA")).apply {
        latitude = lat
        longitude = lon
        countryCode = country
        featureName = "La Espiga"
    }

    @Test
    fun panamaSearchDropsSameNameInSpainAndRanksNearbyResults() {
        val spain = address(40.4, -3.7, "ES")
        val far = address(8.4, -82.4, "PA")
        val near = address(8.9, -79.7, "PA")
        assertEquals(listOf(near, far), rankPanamaAddresses(listOf(spain, far, near, near), 8.95, -79.69))
    }

    @Test
    fun searchOutsidePanamaKeepsProviderOrderAmongLocalResults() {
        val local = address(8.9, -79.7, "PA")
        assertEquals(listOf(local), rankPanamaAddresses(listOf(local), 40.4, -3.7))
        assertTrue(rankPanamaAddresses(listOf(address(40.4, -3.7, "ES")), null, null).isEmpty())
    }
}
