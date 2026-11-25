// Stand-in for the Google Fonts CSS Next asks for while compiling Manrope.
// NEXT_FONT_GOOGLE_MOCKED_RESPONSES points here so a production build does not call Google.
// Any https URL gets the same stylesheet. The file itself is a font already in this repo.
const path = require("node:path");

const font = path.join(__dirname, "../app/fonts/newsreader-roman.woff2");
const css = `/* latin */
@font-face {
  font-family: 'Manrope';
  font-style: normal;
  font-weight: 200 800;
  font-display: swap;
  src: url(${font}) format('woff2');
}
`;

module.exports = new Proxy(
  { "https://fonts.googleapis.com/css2?family=Manrope:wght@200..800&display=swap": css },
  {
    get(target, prop) {
      if (typeof prop === "string" && prop.startsWith("https://")) return target[prop] ?? css;
      return target[prop];
    },
  },
);
