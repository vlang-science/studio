module core

import datatypes.crdt

// CellTextBuffer wraps V stdlib `datatypes.crdt.TextCRDT` for conflict-free collaborative cell editing.
pub struct CellTextBuffer {
pub:
	cell_id  string
	actor_id string
mut:
	doc crdt.TextCRDT
}

// new_cell_text_buffer creates a CRDT-backed text buffer for `cell_id` initialized with `initial_text`.
pub fn new_cell_text_buffer(cell_id string, actor_id string, initial_text string) !CellTextBuffer {
	if cell_id.trim_space().len == 0 {
		return error('core.new_cell_text_buffer: cell_id must not be empty')
	}
	mut doc := if actor_id.trim_space().len > 0 {
		crdt.new_text_crdt_with_id(actor_id.trim_space())
	} else {
		crdt.new_text_crdt()
	}
	if initial_text != '' {
		doc.insert(0, initial_text)!
	}
	return CellTextBuffer{
		cell_id:  cell_id.trim_space()
		actor_id: doc.id()
		doc:      doc
	}
}

// insert inserts `text` at character position `index`.
pub fn (mut b CellTextBuffer) insert(index int, text string) ! {
	b.doc.insert(index, text)!
}

// delete removes `length` characters starting at `index`.
pub fn (mut b CellTextBuffer) delete(index int, length int) ! {
	b.doc.delete(index, length)!
}

// merge deterministically merges another replica's `CellTextBuffer` into `b`.
pub fn (mut b CellTextBuffer) merge(other &CellTextBuffer) ! {
	if b.cell_id != other.cell_id {
		return error('core.CellTextBuffer.merge: mismatched cell_id (`${b.cell_id}` != `${other.cell_id}`)')
	}
	b.doc.merge(&other.doc)
}

// text returns the materialized UTF-8 string of the CRDT buffer.
pub fn (b &CellTextBuffer) text() string {
	return b.doc.to_string()
}

// len returns the current character length of the CRDT buffer.
pub fn (b &CellTextBuffer) len() int {
	return b.doc.len()
}

// sync_to_notebook writes the converged CRDT buffer text back into `nb`'s cell and invalidates downstream dependents.
pub fn (b &CellTextBuffer) sync_to_notebook(mut nb Notebook) ! {
	idx := nb.cell_index(b.cell_id)
	if idx < 0 {
		return error('core.CellTextBuffer.sync_to_notebook: unknown cell `${b.cell_id}`')
	}
	nb.update_cell(b.cell_id, nb.cells[idx].params, b.text())!
}
