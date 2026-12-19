package org.openfilebot.web;

import static java.util.Collections.*;
import static org.junit.Assert.*;

import java.net.URL;
import java.util.Locale;

import org.junit.Test;

import org.openfilebot.WebServices;

public class EpisodeInfoTest {

	@Test
	public void imageIsKeptAndCopied() throws Exception {
		URL image = new URL("https://artworks.thetvdb.com/banners/v4/episode/1/screencap/a.jpg");
		EpisodeInfo info = new EpisodeInfo(WebServices.TheTVDB, Locale.ENGLISH, 10, 20, emptyList(), "overview", null, null, image);

		assertEquals(image, info.getImage());
		assertEquals(image, info.clone().getImage());
	}

	@Test
	public void noImage() {
		EpisodeInfo info = new EpisodeInfo(WebServices.TheTVDB, Locale.ENGLISH, 10, 20, emptyList(), "overview", null, null);

		assertNull(info.getImage());
		assertNull(info.clone().getImage());
	}

}
