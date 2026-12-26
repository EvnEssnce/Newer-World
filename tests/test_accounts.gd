extends TestCase
## Accounts: PBKDF2 password hashes (RFC test vectors, the stored format,
## verifying), the name and password rules, bot names, and a hash stored and
## checked through Persistence (an in-memory database). Rules are built by
## hand, not read from data/.

var rules: AccountRules


func before_each() -> void:
	rules = AccountRules.new()
	rules.account_name_min = 3
	rules.account_name_max = 10
	rules.account_name_chars = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_"
	rules.character_name_min = 3
	rules.character_name_max = 8
	rules.character_name_chars = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
	rules.password_min = 6
	rules.password_max = 12
	rules.max_characters = 2


# --- PasswordHash ---

func test_pbkdf2_matches_the_published_test_vectors() -> void:
	var password := "password".to_utf8_buffer()
	var salt := "salt".to_utf8_buffer()
	assert_eq(PasswordHash.pbkdf2_sha256(password, salt, 1, 32).hex_encode(),
			"120fb6cffcf8b32c43e7225256c4f837a86548c92ccc35480805987cb70be17b")
	assert_eq(PasswordHash.pbkdf2_sha256(password, salt, 2, 32).hex_encode(),
			"ae4d0c95af6b46d32d0adff928f06dd02a303f8ef3c251dfd6e2d85a95474c43")
	assert_eq(PasswordHash.pbkdf2_sha256(password, salt, 4096, 32).hex_encode(),
			"c5e478d59288c841aa530db6845c4c8d962893a001ce4e11a4963873aa98134a")


func test_pbkdf2_empty_password_matches_the_standard() -> void:
	# PBKDF2-HMAC-SHA256("", "salt", 1) = HMAC(empty key, "salt" + INT(1)), from .NET's HMACSHA256.
	assert_eq(PasswordHash.pbkdf2_sha256(PackedByteArray(), "salt".to_utf8_buffer(), 1, 32).hex_encode(),
			"f135c27993baf98773c5cdb40a5706ce6a345cde61b000a67858650cd6a324d7")


func test_pbkdf2_longer_keys_use_more_blocks() -> void:
	var key := PasswordHash.pbkdf2_sha256("pw".to_utf8_buffer(), "salt".to_utf8_buffer(), 3, 40)
	assert_eq(key.size(), 40)
	assert_eq(key.slice(0, 32), PasswordHash.pbkdf2_sha256("pw".to_utf8_buffer(),
			"salt".to_utf8_buffer(), 3, 32), "the first block is the 32-byte key")


func test_stored_hash_holds_scheme_iterations_and_salt() -> void:
	var stored := PasswordHash.make("hunter22", 50, "0123456789abcdef".to_utf8_buffer())
	var parts := stored.split("$")
	assert_eq(parts.size(), 4)
	assert_eq(parts[0], "pbkdf2_sha256")
	assert_eq(parts[1], "50")
	assert_eq(Marshalls.base64_to_raw(parts[2]).get_string_from_utf8(), "0123456789abcdef")
	assert_eq(Marshalls.base64_to_raw(parts[3]).size(), PasswordHash.KEY_BYTES)
	assert_eq(PasswordHash.iterations_of(stored), 50)


func test_verify_accepts_the_password_and_nothing_else() -> void:
	var stored := PasswordHash.make("Correct horse", 20)
	assert_true(PasswordHash.verify("Correct horse", stored))
	assert_false(PasswordHash.verify("correct horse", stored), "case matters")
	assert_false(PasswordHash.verify("Correct horse ", stored))
	assert_false(PasswordHash.verify("", stored))


func test_each_hash_gets_its_own_salt() -> void:
	var a := PasswordHash.make("same password", 10)
	var b := PasswordHash.make("same password", 10)
	assert_true(a != b, "random salts")
	assert_true(PasswordHash.verify("same password", a))
	assert_true(PasswordHash.verify("same password", b))


func test_verify_uses_the_stored_iteration_count() -> void:
	# A hash made with an older count still checks after the setting changes.
	var stored := PasswordHash.make("pass word", 7)
	assert_true(PasswordHash.verify("pass word", stored))
	var other := stored.replace("$7$", "$8$")
	assert_false(PasswordHash.verify("pass word", other))


func test_malformed_hashes_never_verify() -> void:
	for stored in ["", "plain", "pbkdf2_sha256$10$abc", "md5$10$c2FsdA==$a2V5",
			"pbkdf2_sha256$x$c2FsdA==$a2V5", "pbkdf2_sha256$0$c2FsdA==$a2V5",
			"pbkdf2_sha256$99999999999$c2FsdA==$a2V5", "pbkdf2_sha256$10$$a2V5"]:
		assert_false(PasswordHash.verify("password", stored), stored)
	assert_eq(PasswordHash.iterations_of("plain"), 0)


func test_unicode_passwords_round_trip() -> void:
	var stored := PasswordHash.make("pässwörd🔥", 5)
	assert_true(PasswordHash.verify("pässwörd🔥", stored))
	assert_false(PasswordHash.verify("passwörd🔥", stored))


func test_constant_time_compare() -> void:
	assert_true(PasswordHash.equal_constant_time(PackedByteArray([1, 2, 3]), PackedByteArray([1, 2, 3])))
	assert_false(PasswordHash.equal_constant_time(PackedByteArray([1, 2, 3]), PackedByteArray([1, 2, 4])))
	assert_false(PasswordHash.equal_constant_time(PackedByteArray([1, 2]), PackedByteArray([1, 2, 3])))


# --- AccountRules ---

func test_account_names() -> void:
	assert_eq(rules.account_name_error("ash_99"), "")
	assert_eq(rules.account_name_error("abc"), "", "the minimum length is allowed")
	assert_eq(rules.account_name_error("abcdefghij"), "", "the maximum length is allowed")
	assert_true(rules.account_name_error("ab").contains("at least 3"))
	assert_true(rules.account_name_error("abcdefghijk").contains("at most 10"))
	assert_true(rules.account_name_error("ash 99").contains("\" \""))
	assert_true(rules.account_name_error("ash-99").contains("\"-\""))
	assert_true(rules.account_name_error("äsh99").contains("\"ä\""))


func test_character_names() -> void:
	assert_eq(rules.character_name_error("Ashwyn"), "")
	assert_true(rules.character_name_error("As").contains("at least 3"))
	assert_true(rules.character_name_error("Ashwynnnn").contains("at most 8"))
	assert_true(rules.character_name_error("Ash9").contains("\"9\""), "letters only here")
	rules.character_name_chars += "_"
	assert_true(rules.character_name_error("_Ash").contains("start with a letter"))
	assert_eq(rules.character_name_error("Ash_"), "")


func test_blocked_words_in_names() -> void:
	rules.blocked_contains = PackedStringArray(["dung", "rot", "piss"])
	rules.blocked_whole = PackedStringArray(["bum"])
	rules.allowed_words = PackedStringArray(["carrot"])
	rules.character_name_max = 16
	rules.account_name_max = 16
	assert_eq(rules.character_name_error("Dungeater"), AccountRules.BLOCKED_NAME)
	assert_eq(rules.character_name_error("BigDUNG"), AccountRules.BLOCKED_NAME, "any case, anywhere")
	assert_eq(rules.character_name_error("Duuuunng"), AccountRules.BLOCKED_NAME, "repeats squeezed")
	assert_eq(rules.account_name_error("d_u_n_g"), AccountRules.BLOCKED_NAME, "non-letters dropped")
	assert_eq(rules.account_name_error("dun9_lord"), AccountRules.BLOCKED_NAME, "look-alikes")
	assert_eq(rules.character_name_error("Bum"), AccountRules.BLOCKED_NAME, "a whole word")
	assert_eq(rules.character_name_error("Bumble"), "", "whole words only as the whole name")
	assert_eq(rules.character_name_error("Carrotte"), "", "allowed words cut out first")
	assert_eq(rules.character_name_error("Carrotrot"), AccountRules.BLOCKED_NAME)
	assert_eq(rules.character_name_error("Pisa"), "", "a short word isn't squeezed into others")
	assert_eq(rules.character_name_error("Ashwyn"), "")


func test_the_real_name_filter() -> void:
	var real := AccountRules.from_tuning()
	assert_true(real.blocked_contains.size() > 10)
	for name in ["Fuuuckface", "Sh1tlord", "Assassin", "Peacock", "Dickens", "Annalise", "Ashton"]:
		var blocked := real.blocked_name(name)
		assert_eq(blocked, name in ["Fuuuckface", "Sh1tlord"], name)


func test_rename_rules() -> void:
	var mine := [{"id": 4, "name": "Ashwyn", "class_id": "fighter"},
			{"id": 9, "name": "Corva", "class_id": "mage"}]
	assert_eq(rules.rename_error(mine, 4, "Embra"), "")
	assert_eq(rules.rename_error(mine, 4, "ashwyn"), "", "a change of case is a rename")
	assert_eq(rules.rename_error(mine, 4, "Ashwyn"), "That's already its name.")
	assert_eq(rules.rename_error(mine, 7, "Embra"), "That character isn't yours.",
			"another account's character (not in this list)")
	assert_eq(rules.rename_error([], 4, "Embra"), "That character isn't yours.")
	assert_true(rules.rename_error(mine, 4, "Em").contains("at least 3"), "the name rules")
	rules.blocked_contains = PackedStringArray(["dung"])
	assert_eq(rules.rename_error(mine, 9, "Dungy"), AccountRules.BLOCKED_NAME, "the name filter")


func test_the_rename_cooldown() -> void:
	rules.rename_cooldown = 7 * 86400
	var now := 1_800_000_000
	var mine := [{"id": 4, "name": "Ashwyn", "class_id": "fighter", "renamed_at": 0},
			{"id": 9, "name": "Corva", "class_id": "mage", "renamed_at": now - 86400}]
	assert_eq(rules.rename_error(mine, 4, "Embra", now), "", "never renamed: free")
	assert_eq(rules.rename_error(mine, 9, "Embra", now), "Corva can be renamed again in 6 days.")
	assert_eq(rules.rename_error(mine, 9, "corva", now), "Corva can be renamed again in 6 days.",
			"a change of case waits too while the cooldown runs")
	assert_eq(rules.rename_error(mine, 9, "Embra", now + 6 * 86400), "", "a week later")
	assert_eq(rules.rename_error(mine, 9, "Embra", now + 6 * 86400 - 1),
			"Corva can be renamed again in 1 s.")
	assert_eq(rules.rename_error(mine, 9, "Corva", now), "That's already its name.",
			"the same name says so first")
	assert_eq(rules.rename_wait(0, now), 0)
	assert_eq(rules.rename_wait(now - 86400, now), 6 * 86400)
	assert_eq(rules.rename_wait(now - 8 * 86400, now), 0, "long past")
	rules.rename_cooldown = 0
	assert_eq(rules.rename_wait(now, now), 0, "no cooldown")
	assert_eq(rules.rename_error(mine, 9, "Embra", now), "")
	assert_true(AccountRules.starts_rename_cooldown("Corva", "Embra"))
	assert_false(AccountRules.starts_rename_cooldown("corva", "Corva"), "a change of case only")


func test_rename_wait_and_date_texts() -> void:
	assert_eq(AccountRules.wait_text(6 * 86400 + 5), "7 days", "rounded up")
	assert_eq(AccountRules.wait_text(2 * 86400), "2 days")
	assert_eq(AccountRules.wait_text(47 * 3600 + 1), "48 h")
	assert_eq(AccountRules.wait_text(3600), "1 h")
	assert_eq(AccountRules.wait_text(3599), "60 min")
	assert_eq(AccountRules.wait_text(61), "2 min")
	assert_eq(AccountRules.wait_text(59), "59 s")
	assert_eq(AccountRules.wait_text(0), "1 s")
	# 2026-12-16 09:30 and later, as local unix seconds (UTC fields).
	var morning := int(Time.get_unix_time_from_datetime_string("2026-12-16T09:30:00"))
	assert_eq(AccountRules.available_text(morning + 4 * 3600 + 35 * 60, morning), "2:05 PM",
			"later today: the time")
	assert_eq(AccountRules.available_text(morning + 150 * 60, morning), "12:00 PM")
	assert_eq(AccountRules.available_text(morning + 60, morning), "9:31 AM")
	assert_eq(AccountRules.available_text(morning + 7 * 86400, morning), "Dec 23", "another day: the date")
	assert_eq(AccountRules.available_text(morning + 15 * 3600, morning), "Dec 17", "after midnight")
	assert_eq(AccountRules.available_text(morning + 17 * 86400, morning), "Jan 2")


func test_leaving_the_world_for_character_select() -> void:
	assert_eq(AccountRules.leave_world_error(false, 0, 60, true), "")
	assert_eq(AccountRules.leave_world_error(false, 90, 60, true),
			"You can't go to character select in combat (2 s).")
	assert_eq(AccountRules.leave_world_error(false, 90, 60, false), "", "combat allowed")
	assert_eq(AccountRules.leave_world_error(true, 0, 60, false),
			"You can't go to character select while defeated.", "never while defeated")


func test_passwords() -> void:
	assert_eq(rules.password_error("abcdef"), "")
	assert_eq(rules.password_error("any chars ok"), "", "spaces and anything else are allowed")
	assert_true(rules.password_error("abcde").contains("at least 6"))
	assert_true(rules.password_error("abcdefghijklm").contains("at most 12"))


func test_character_count() -> void:
	assert_eq(rules.character_count_error(0), "")
	assert_eq(rules.character_count_error(1), "")
	assert_true(rules.character_count_error(2).contains("at most 2"))


func test_bot_character_names_pass_the_rules() -> void:
	assert_eq(AccountService.bot_character_name(1234567890), "Botbcdefghija")
	rules.character_name_max = 16
	assert_eq(rules.character_name_error(AccountService.bot_character_name(2147483647)), "")
	assert_true(AccountService.bot_character_name(11) != AccountService.bot_character_name(12))


func test_bot_names_avoid_the_name_filter() -> void:
	rules.blocked_contains = PackedStringArray(["boob", "jihad"])
	rules.account_name_max = 20
	rules.character_name_max = 16
	# The filter reads 8 as b and 0 as o: this id's account name spells "boob".
	assert_true(rules.blocked_name("bot_518060828"))
	var account := AccountService.bot_account_name(518060828, rules)
	assert_eq(account, "bot_fbiagaici")
	assert_false(rules.blocked_name(account))
	assert_eq(rules.account_name_error(account), "")
	assert_eq(AccountService.bot_account_name(1234, rules), "bot_1234", "kept when allowed")
	assert_eq(AccountService.bot_account_name(518060828), "bot_518060828", "no rules, no check")
	# 98703 as a-j letters is "jihad": the next run of letters instead.
	assert_eq(AccountService.bot_character_name(98703), "Botjihad")
	var character := AccountService.bot_character_name(98703, rules)
	assert_eq(character, "Bottsrkn")
	assert_false(rules.blocked_name(character))
	assert_eq(rules.character_name_error(character), "")
	assert_eq(AccountService.bot_character_name(1234567890, rules), "Botbcdefghija")


# --- Through Persistence ---

func test_hash_stored_in_an_account_verifies_after_lookup() -> void:
	if not Persistence.available():
		return
	var p := Persistence.new()
	assert_true(p.open(":memory:"), p.last_error)
	var stored := PasswordHash.make("open sesame", 10)
	var id := p.create_account("Ashwyn", stored)
	assert_true(id > 0, p.last_error)
	var account := p.find_account("ASHWYN")
	assert_eq(account.get("id"), id, "names are found ignoring case")
	assert_true(PasswordHash.verify("open sesame", account["password_hash"]))
	assert_false(PasswordHash.verify("open sesame!", account["password_hash"]))
	assert_eq(p.create_account("ashwyn", stored), 0, "taken ignoring case")
	p.close()


func test_new_account_page_checks_both_passwords() -> void:
	var real := AccountRules.from_tuning()
	var password := "a".repeat(real.password_min)
	assert_eq(ConnectMenu.new_account_error(real, "Wrenna", password, password), "")
	assert_eq(ConnectMenu.new_account_error(real, "Wrenna", password, password + "b"),
			"The two passwords don't match.")
	assert_false(ConnectMenu.new_account_error(real, "", password, password).is_empty(), "a name is needed")
	assert_false(ConnectMenu.new_account_error(real, "Wrenna", "", "").is_empty(), "a password is needed")
