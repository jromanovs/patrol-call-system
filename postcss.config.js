// cssnano 10 runs its default preset when none is named, and refuses a
// preset named by a string; the browsers are those of package.json.
module.exports = {
  plugins: [require("autoprefixer"), require("cssnano")()],
};
