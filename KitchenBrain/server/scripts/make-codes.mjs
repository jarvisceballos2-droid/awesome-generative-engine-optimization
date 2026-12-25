// Makes the beta's codes on this Mac, once: `node scripts/make-codes.mjs ~/kitchen-brain-beta.env "$HOME/Desktop/Kitchen Brain codes.txt"`
// The first file is for the server, the second is for the owner to read and hand out. Neither goes in the repository, and nothing is printed.
import { randomInt } from 'node:crypto';
import { existsSync, writeFileSync } from 'node:fs';

const [, , envFile, listFile] = process.argv;
if (!envFile || !listFile) { console.error('Give the two files to write.'); process.exit(1); }
if (existsSync(envFile)) { console.log('The codes are already made.'); process.exit(0); }

const letters = 'abcdefghjkmnpqrstuvwxyz23456789'; // none that look alike
const random = (n) => Array.from({ length: n }, () => letters[randomInt(letters.length)]).join('');
const foods = ['maple', 'olive', 'basil', 'mango', 'pecan', 'thyme', 'lemon', 'honey', 'cocoa', 'peach', 'plum', 'fig', 'clove', 'sage', 'dill', 'cumin', 'mint', 'pear', 'kale', 'beet'];
const houses = foods.map((food, i) => [`House ${i + 1}`, `kb-${food}-${random(8)}`]);
const others = [['You', `kb-owner-${random(8)}`], ['Apple review', `kb-apple-${random(8)}`], ['Setup check', `kb-setup-${random(8)}`]];
const owner = Array.from({ length: 4 }, () => random(5)).join('-');
const secret = { mode: 0o600, flag: 'wx' };

writeFileSync(envFile, `TESTER_CODES=${[...houses, ...others].map(([name, code]) => `${code}=${name}`).join(',')}\nOWNER_CODE=${owner}\n`, secret);
writeFileSync(listFile.replace(/(\.txt)$/, existsSync(listFile) ? ` ${Date.now()}$1` : '$1'), `KITCHEN BRAIN: YOUR CODES

Your private page: https://kitchen-brain-beta-5tz8.vercel.app/owner.html
It shows what testers say, what is spent, and has a "Test the AI" button.
Your owner code opens it. Never give it to anyone: ${owner}

For your own phone: ${others[0][1]}
For Apple's review notes: ${others[1][1]}

ONE CODE FOR EACH HOUSE. Write the name next to it as you hand it out.

${houses.map(([name, code]) => `${name.padEnd(9)} ${code.padEnd(18)} given to: `).join('\n')}
`, secret);
console.log('Made 20 house codes, your own code, one for Apple and your owner code.');
