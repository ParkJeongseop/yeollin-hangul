package com.parkjeongseop.hwp.home

import java.text.Collator

/** 홈의 최근 문서 목록에 검색어와 정렬 방식을 적용한다. */
object RecentListing {
    /**
     * [query] 가 이름에 들어 있는 항목만 남긴다(대소문자를 가리지 않는다).
     * [byName] 이면 이름순, 아니면 받은 순서(최근 연 순서)를 그대로 둔다.
     */
    fun <T> apply(items: List<T>, query: String, byName: Boolean, name: (T) -> String): List<T> {
        val needle = query.trim()
        val matched = if (needle.isEmpty()) items else items.filter { name(it).contains(needle, ignoreCase = true) }
        if (!byName) return matched
        val collator = Collator.getInstance()
        return matched.sortedWith { a, b -> collator.compare(name(a), name(b)) }
    }
}
