package org.openfilebot;

import static org.junit.Assert.*;

import java.util.Map;

import org.junit.Test;

public class SettingsApiKeyTest {

	@Test
	public void environmentVariableName() {
		assertEquals("OPENFILEBOT_APIKEY_THEMOVIEDB", Settings.getApiKeyEnvironmentVariable("themoviedb"));
		assertEquals("OPENFILEBOT_APIKEY_FANART_TV", Settings.getApiKeyEnvironmentVariable("fanart.tv"));
	}

	@Test
	public void systemPropertyWins() {
		Map<String, String> props = Map.of("org.openfilebot.apikey.omdb", "prop-key");
		Map<String, String> env = Map.of("OPENFILEBOT_APIKEY_OMDB", "env-key");
		assertEquals("prop-key", Settings.getUserApiKey("omdb", props::get, env::get));
	}

	@Test
	public void environmentUsedWhenNoProperty() {
		Map<String, String> env = Map.of("OPENFILEBOT_APIKEY_FANART_TV", " env-key ");
		assertEquals("env-key", Settings.getUserApiKey("fanart.tv", k -> null, env::get));
	}

	@Test
	public void blankOverridesIgnored() {
		Map<String, String> props = Map.of("org.openfilebot.apikey.omdb", " ");
		Map<String, String> env = Map.of("OPENFILEBOT_APIKEY_OMDB", "");
		assertNull(Settings.getUserApiKey("omdb", props::get, env::get));
	}

	@Test
	public void bundledKeyByDefault() {
		if (Settings.getUserApiKey("themoviedb", System::getProperty, System::getenv) == null) {
			assertEquals(Settings.getApplicationProperty(Settings.isAppStore() ? "com.apikey.themoviedb" : "apikey.themoviedb"), Settings.getApiKey("themoviedb"));
		}
	}

}
