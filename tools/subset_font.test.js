const assert = require("node:assert/strict");
const test = require("node:test");
const { fontCharacters } = require("./subset_font");

const code = (character) => character.codePointAt(0);

test("the core's font keeps GB 2312 and every game's words; a game's own keeps that game's words alone", () => {
  const core = new Set(fontCharacters());
  const mfarm = new Set(fontCharacters("mfarm"));
  for (const words of ["Ship 3", "要买多少？", "麦田物语"]) {
    for (const character of words) {
      assert.ok(core.has(code(character)), `the core's font keeps ${character}`);
      assert.ok(mfarm.has(code(character)), `MFarm's keeps ${character}`);
    }
  }
  // 鑫 is in GB 2312 but in none of MFarm's words.
  assert.ok(core.has(code("鑫")));
  assert.ok(!mfarm.has(code("鑫")));
  assert.ok(mfarm.size < core.size / 5, `${mfarm.size} characters for MFarm, ${core.size} for the core`);
  assert.throws(() => fontCharacters("no-such-game"), /No game 'no-such-game'/);
});
