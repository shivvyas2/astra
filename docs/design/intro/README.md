# Astrya · First light

The first-run introduction in the iPhone app is `mobile/Sanchara/Resources/AstryaIntro.mp4`: a 26-second portrait film, 1080 × 1920 at 24 frames a second, with the original stereo score. The film contains only the pictures. Captions, the Skip button, the tilt-driven stars, the touch glow and the haptics are drawn by the app over it, so the same movie works in English, Hindi and Gujarati, on iPhone and iPad. Sound plays unless something else is already playing. Returning visitors can replay it from the sign-in screen.

The Earth and Moon are illustrative 3D renderings. The rings describe chart systems, not a particular person's chart. The 24th is an example of Astrya's birth-number calculation. Predictions are AI interpretations that the reader can check against outcomes.

The scene is drawn around a centre at 41% of the height, sized to the width, which leaves the lower third for the captions. The star field, the glows and a faint rising dust cover the whole frame.

| Seconds | Picture | Haptics on supported iPhones |
| --- | --- | --- |
| 0–6 | Earth's limb, lunar sight line and typed opening headline; a shooting star | Soft taps on visible characters |
| 6–13 | Lunar close-up, angular chart, zodiac wheel; constellations draw themselves below the status bar and in the band between the chart and the captions; a shooting star | 7.5, 10.5 |
| 13–19 | 24 becomes 2 + 4, then 6, while the Moon circles with a trail behind it; a shooting star | 14.6, 16.8 |
| 19–26 | Eclipse, separation and centered Astrya wordmark | A swell from 19.0, ending at 21.4 |

A ring of light leaves the centre on each beat: 7.5, 10.5, 14.6, 16.8 and 21.4 seconds. The first headline reveals one character every 85 ms after a short lead-in. The scene fades out from 23.7 to 24.65 seconds and the logo fades in from 24.25 to 25.55 seconds, then travels to its place on the sign-in screen. Haptics come from the app's player clock and aren't part of the MP4.

## Credits and source

Earth texture from [NASA SVS, Greg Shirah, Equirectangular Projected Earth](https://svs.gsfc.nasa.gov/3615/), Blue Marble data courtesy Reto Stöckli, NASA/GSFC. Moon texture from [NASA SVS, Ernie Wright, CGI Moon Kit](https://svs.gsfc.nasa.gov/4720/), NASA/GSFC/Arizona State University. Original animation, graphic overlays and synthesized score for Astrya.

[render.sh](render.sh) downloads both surface maps, synthesizes the score with [score.cjs](score.cjs), draws every frame with [film.cpp](film.cpp) (Cairo) and encodes the movie into the app's resources as HEVC, converted and tagged as BT.709 so its colours match the app's. It assumes macOS with Cairo (found through pkg-config), clang++, Node and FFmpeg built with libx265. Run it from the repository root. `./film 9` draws only the frame at 9 seconds, for checking a change. The app only needs the bundled movie.
