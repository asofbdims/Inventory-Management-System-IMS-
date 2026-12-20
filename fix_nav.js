var fs = require('fs');
var c = fs.readFileSync('stock-management-system.html', 'utf8');

// Find and remove the sciRecentCard div
// The card has id="sciRecentCard" and contains the Recent Submissions content
// We need to remove the entire card div

// Find the position of the card start
var startMarker = 'id="sciRecentCard"';
var startIdx = c.indexOf(startMarker);
if (startIdx === -1) {
  console.log('sciRecentCard not found');
  process.exit(0);
}

// Find the end of the card - look for the pattern after the card content
// The card ends before the next major section
var endMarker = 'renderEditor();';
var endIdx = c.indexOf(endMarker, startIdx);
// If renderEditor is not found after, search for another marker
if (endIdx === -1) {
  endIdx = c.indexOf('\\n  }', startIdx);
}
if (endIdx === -1) {
  console.log('Could not find end marker, keeping card');
  process.exit(0);
}

// Remove the card - from startIdx to endIdx+100 to include the closing structure
c = c.substring(0, startIdx) + c.substring(endIdx + 100);
fs.writeFileSync('stock-management-system.html', c);
console.log('Removed Recent Submissions card, new length:', c.length);
"