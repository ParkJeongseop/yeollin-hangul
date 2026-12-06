package com.parkjeongseop.hwp.home

import org.junit.Assert.assertEquals
import org.junit.Test

class RecentListingTest {
    private val items = listOf("보고서.hwp", "Agenda.hwpx", "회의록.hwp", "agenda-old.hwp")

    @Test
    fun keepsRecentOrderWithoutQuery() {
        assertEquals(items, RecentListing.apply(items, "  ", byName = false) { it })
    }

    @Test
    fun filtersByNameIgnoringCase() {
        assertEquals(listOf("Agenda.hwpx", "agenda-old.hwp"), RecentListing.apply(items, "AGENDA", byName = false) { it })
        assertEquals(listOf("회의록.hwp"), RecentListing.apply(items, " 회의 ", byName = false) { it })
        assertEquals(emptyList<String>(), RecentListing.apply(items, "없는이름", byName = false) { it })
    }

    @Test
    fun sortsByNameWithoutSeparatingCase() {
        assertEquals(
            listOf("Agenda.hwp", "budget.hwp", "Contract.hwp"),
            RecentListing.apply(listOf("budget.hwp", "Contract.hwp", "Agenda.hwp"), "", byName = true) { it },
        )
        assertEquals(listOf("가.hwp", "나.hwp", "다.hwp"), RecentListing.apply(listOf("나.hwp", "다.hwp", "가.hwp"), "", byName = true) { it })
    }
}
