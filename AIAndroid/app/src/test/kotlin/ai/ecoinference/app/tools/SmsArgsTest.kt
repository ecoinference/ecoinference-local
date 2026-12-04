package ai.ecoinference.app.tools

import org.junit.Assert.assertEquals
import org.junit.Test

/** send_sms argument parsing — mirrors iOS SmsURLTests' intent (message text
 *  must reach the composer intact). */
class SmsArgsTest {

    @Test fun parsesPlainArgs() {
        assertEquals("+15551234567" to "Hello!",
            HardwareTools.parseSmsArgs("""{"to":"+15551234567","message":"Hello!"}"""))
    }

    @Test fun keepsEscapedQuotesAndNewlines() {
        assertEquals("555" to "He said \"hi\"\nsee you & bye + 1",
            HardwareTools.parseSmsArgs("""{"to":"555","message":"He said \"hi\"\nsee you & bye + 1"}"""))
    }

    @Test fun lenientFallbackForNonJson() {
        assertEquals("555" to "hi there",
            HardwareTools.parseSmsArgs("""{"to":"555","message":"hi there",}"""))  // trailing comma: invalid JSON
    }

    @Test fun missingFieldsAreBlank() {
        assertEquals("" to "", HardwareTools.parseSmsArgs("""{"foo":1}"""))
    }
}
