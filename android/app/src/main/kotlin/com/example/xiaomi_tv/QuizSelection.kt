package com.example.xiaomi_tv

object QuizSelection {
    // Exhaust the shuffled pool before allowing repeats; always supply n+2.
    fun <T> pick(bank: List<T>, count: Int, subject: (T) -> String): List<T> {
        require(bank.isNotEmpty() && count > 0)
        val result = mutableListOf<T>()
        while (result.size < count) {
            val pool = bank.shuffled().toMutableList()
            val first = pool.distinctBy(subject).shuffled().take(count - result.size)
            result.addAll(first)
            pool.removeAll(first.toSet())
            result.addAll(pool.take(count - result.size))
        }
        return result.shuffled()
    }
}
