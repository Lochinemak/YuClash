package com.follow.clash

import com.follow.clash.plugins.ServiceChannel
import org.junit.Assert.assertEquals
import org.junit.Test

class PluginChannelNamesTest {
    @Test
    fun `service channel uses the Flutter package namespace`() {
        assertEquals("com.yucloud.clash/service", ServiceChannel.NAME)
    }
}
