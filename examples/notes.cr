require "../src/faceplate"

# Run it:
#   crystal run examples/notes.cr -- new "buy milk"
#   crystal run examples/notes.cr -- list
#   crystal run examples/notes.cr -- list --archived
#   crystal run examples/notes.cr -- search milk
#   crystal run examples/notes.cr -- --help
macro with_shared_flags
  option verbose : Bool = false, short: "v", description: "Verbose output"
end

module Notes
  class Store
    record Note, id : Int32, title : String, archived : Bool

    @@notes = [
      Note.new(1, "buy milk", false),
      Note.new(2, "submit timesheet", false),
      Note.new(3, "old note", true),
    ]

    def self.all(include_archived : Bool) : Array(Note)
      include_archived ? @@notes : @@notes.reject(&.archived)
    end

    def self.find(id : Int32) : Note?
      @@notes.find { |note| note.id == id }
    end

    def self.add(title : String) : Note
      next_id = @@notes.max_of(&.id) + 1
      note = Note.new(next_id, title, false)
      @@notes << note
      note
    end

    def self.remove(id : Int32) : Bool
      before = @@notes.size
      @@notes.reject! { |note| note.id == id }
      @@notes.size < before
    end

    def self.search(query : String) : Array(Note)
      normalized_query = query.downcase
      @@notes.select(&.title.downcase.includes?(normalized_query))
    end
  end

  class New < Faceplate::Command
    description "Create a new note"
    with_shared_flags
    argument title : String, description: "Note title"

    def call : Int32?
      note = Store.add(title)
      stderr.puts "(new note ##{note.id})" if verbose?
      stdout.puts "##{note.id}: #{note.title}"
      0
    end
  end

  class List < Faceplate::Command
    description "List all notes"
    with_shared_flags
    flag archived, description: "Include archived notes"

    def call : Int32?
      Store.all(archived?).each { |note| stdout.puts "##{note.id}: #{note.title}" }
      0
    end
  end

  class Show < Faceplate::Command
    description "Print a single note by ID"
    with_shared_flags
    argument id : Int32, description: "Note ID"

    def call : Int32?
      note = Store.find(id)
      if note.nil?
        stderr.puts "no note ##{id}"
        return 1
      end
      stdout.puts "##{note.id}: #{note.title}"
      stdout.puts "archived" if note.archived
      0
    end
  end

  class Remove < Faceplate::Command
    description "Delete a note by ID"
    with_shared_flags
    argument id : Int32, description: "Note ID"

    def call : Int32?
      if Store.remove(id)
        stderr.puts "(removed ##{id})" if verbose?
        0
      else
        stderr.puts "no note ##{id}"
        1
      end
    end
  end

  class Search < Faceplate::Command
    description "Search notes by substring"
    with_shared_flags
    argument query : String, description: "Search query"

    def call : Int32?
      results = Store.search(query)
      if results.empty?
        stderr.puts "no matches"
        return 1
      end
      results.each { |note| stdout.puts "##{note.id}: #{note.title}" }
      0
    end
  end

  class App < Faceplate::Command
    name "notes"
    description "A tiny notes manager"
    version "1.0.0"

    builtin_completion

    subcommand New, group: "Editing"
    subcommand Remove, aliases: %w[rm], group: "Editing"
    subcommand List, group: "Browsing"
    subcommand Show, group: "Browsing"
    subcommand Search, group: "Browsing"
  end
end

Notes::App.run
