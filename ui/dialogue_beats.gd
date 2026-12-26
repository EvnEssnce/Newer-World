class_name DialogueBeats
extends RefCounted
## Cuts what an NPC says into the short pieces the DialoguePanel shows one at a
## time ("beats"), and how many letters of one are out yet. Pure, unit tested
## (tests/test_dialogue_beats.gd).


## `text` cut between sentences into beats of about the same length, at most
## `max_letters` each (a single longer sentence stays whole). 0 or less = never
## cut. Nothing is lost: joined with spaces, the beats are the text again.
static func split(text: String, max_letters: int) -> PackedStringArray:
	text = text.strip_edges()
	if text.is_empty():
		return PackedStringArray()
	if max_letters <= 0 or text.length() <= max_letters:
		return PackedStringArray([text])
	var sentences := _sentences(text)
	var pieces := ceili(text.length() / float(max_letters))
	while true:
		var beats := _pack(sentences, text.length() / float(pieces), max_letters)
		# Even lengths first; more pieces only while one is still too long.
		if beats.size() <= pieces or pieces >= sentences.size():
			return beats
		pieces += 1
	return PackedStringArray([text])


## The beats of every line, in order.
static func of_lines(lines: PackedStringArray, max_letters: int) -> PackedStringArray:
	var beats := PackedStringArray()
	for line in lines:
		beats.append_array(split(line, max_letters))
	return beats


## Letters shown `elapsed` seconds into a beat (`letters_per_second` 0 or less
## = all of it at once).
static func letters_out(length: int, elapsed: float, letters_per_second: float) -> int:
	if letters_per_second <= 0.0:
		return length
	return clampi(floori(elapsed * letters_per_second), 0, length)


## The line a greeting shows the `visit`th time (0, 1, 2...): one of `lines`,
## in turn.
static func greeting(lines: PackedStringArray, visit: int) -> String:
	return lines[posmod(visit, lines.size())] if not lines.is_empty() else ""


static func _pack(sentences: PackedStringArray, target: float, max_letters: int) -> PackedStringArray:
	var beats := PackedStringArray()
	var beat := ""
	for sentence in sentences:
		var joined := sentence if beat.is_empty() else beat + " " + sentence
		if not beat.is_empty() and (joined.length() > max_letters
				or beat.length() + sentence.length() / 2.0 > target):
			beats.append(beat)
			beat = sentence
		else:
			beat = joined
	if not beat.is_empty():
		beats.append(beat)
	return beats


## A sentence ends at . ! or ? before a space and something that isn't a small
## letter ("Oh... oh, no." is one).
static func _sentences(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	var start := 0
	for i in range(1, text.length() - 1):
		if text[i] != " " or not text[i - 1] in [".", "!", "?"]:
			continue
		var next := text[i + 1]
		if next == next.to_lower() and next != next.to_upper():
			continue
		out.append(text.substr(start, i - start))
		start = i + 1
	out.append(text.substr(start))
	return out
