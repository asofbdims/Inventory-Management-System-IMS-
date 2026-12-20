var fs = require('fs');
var c = fs.readFileSync('stock-management-system.html', 'utf8');
// Remove ALL status: "pending" entries first
c = c.replace(/status: "pending",/g, '');
console.log('Removed all status pending entries');
// Now add just one
var insertAfter = 'sciData: f.sciData || {}';
var insertAfterIdx = c.indexOf(insertAfter);
if (insertAfterIdx > 0) {
  var before = c.substring(0, insertAfterIdx + insertAfter.length);
  var after = c.substring(insertAfterIdx);
  c = before + 'status: "pending",\n' + after;
  console.log('Added status: pending after sciData');
} else {
  console.log('Could not find sciData line');
}
fs.writeFileSync('stock-management-system.html', c);
console.log('Done cleanup');