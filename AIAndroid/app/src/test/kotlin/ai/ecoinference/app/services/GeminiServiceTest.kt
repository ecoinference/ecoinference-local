package ai.ecoinference.app.services

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class GeminiServiceTest {

    @Test fun busyAnswersAreRetried() {
        assertTrue(GeminiService.isRetryable(503))
        assertTrue(GeminiService.isRetryable(429))
        assertTrue(GeminiService.isRetryable(500))
        assertFalse(GeminiService.isRetryable(400))
        assertFalse(GeminiService.isRetryable(403))
        assertFalse(GeminiService.isRetryable(0))
    }

    @Test fun planRetriesThenTriesTheOtherModel() {
        assertEquals(
            listOf("gemini-flash-lite-latest" to 0L, "gemini-flash-lite-latest" to 1500L, "gemini-flash-latest" to 0L),
            GeminiService.attemptPlan(GeminiService.DEFAULT_MODEL),
        )
        assertEquals(2, GeminiService.attemptPlan(GeminiService.FALLBACK_MODEL).size)
    }
}
