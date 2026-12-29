import {test} from 'node:test';
import assert from 'node:assert/strict';
import {formatPhone,completePhone} from '../public/phone-format.js';
test('Russian phone mask accepts national, 8 and +7 paste and rejects incomplete input locally',()=>{
  for(const p of ['9000000000','89000000000','+7 (900) 000-00-00','79000000000']){assert.equal(formatPhone(p),'+7 (900) 000-00-00');assert.equal(completePhone(p),'+79000000000');}
  assert.equal(formatPhone(''),'+7 ');assert.equal(formatPhone('790'),' +7 (90'.trimStart());assert.throws(()=>completePhone('+7 (900)'),/invalid_phone/);
});
