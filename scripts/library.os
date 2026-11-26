# library.os - the Altair talks to MySQL over its second 88-2SIO port
let db = Database.new()
db.connect("localhost", "altair", "altair8800", "objasm_library")
print "Connected: " + db + " isA Object = " + db.isA("Object")

print "--- class hierarchy (reflection) ---"
let rs = db.query("SELECT class_name, extends_class, kind FROM v_class_hierarchy ORDER BY extends_class, class_name")
while rs.next()
  print rs.get("class_name") + " extends " + rs.get("extends_class") + " (" + rs.get("kind") + ")"
end
rs.close()

print "--- catalogue (polymorphic view) ---"
let rs = db.query("SELECT item_id, class_name, status, description FROM v_items ORDER BY item_id")
let n = 0
while rs.next()
  print "#" + rs.get("item_id") + " " + rs.get("class_name") + ": " + rs.get("description") + " [" + rs.get("status") + "]"
  n = n + 1
end
print n + " items"

print "--- constructor, methods, destructor ---"
let title = "Altair BASIC Reference Manual"
db.exec("CALL book_new('" + db.escape(title) + "', 1975, '0000000008800', 'MITS', 120, @id)")
let r = db.query("SELECT @id AS id")
r.next()
let id = r.getInt("id")
print "new Book #" + id + ": " + title
let loan = db.query("CALL item_checkout(" + id + ", 1)")
loan.next()
print "checked out, loan " + loan.get("loan_id") + " due " + loan.get("due_on")
db.exec("CALL item_return(" + id + ")")
print "returned"
db.exec("CALL item_delete(" + id + ")")
print "destroyed Book #" + id

print "--- active loans ---"
let rs = db.query("SELECT title, member_name, due_on, fine_cents FROM v_active_loans")
while rs.next()
  print rs.get(0) + " -> " + rs.get(1) + ", due " + rs.get(2) + ", fine " + rs.getInt(3) + " cents"
end
let changed = db.exec("UPDATE library_item SET status = status WHERE item_type = 'BOOK'")
print "exec() reports " + changed + " rows matched/changed"
db.close()
