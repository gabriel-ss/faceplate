require "./command"

module Faceplate
  # Preorder traversal yielding each command's path and class.
  module TreeWalker
    extend self

    MAX_PATHS = 10_000

    def walk(
      klass : Command.class,
      path : Array(String),
      max_paths : Int32 = MAX_PATHS,
      count : Int32 = 0,
      &block : Array(String), Command.class ->
    ) : Int32
      walk_inner(klass, path, Set(Command.class).new, count, max_paths, &block)
    end

    private def walk_inner(
      klass : Command.class,
      path : Array(String),
      ancestors : Set(Command.class),
      count : Int32,
      max_paths : Int32,
      &block : Array(String), Command.class ->
    ) : Int32
      return count unless ancestors.add?(klass)
      count += 1
      if count > max_paths
        raise InternalError.new(
          "subcommand tree expands to more than #{max_paths} documented paths — shared subcommand classes registered under many parents form a DAG whose every distinct path is rendered separately, which grows exponentially. Reduce shared-subcommand nesting.",
        )
      end
      block.call(path, klass)
      klass.schema.each_subcommand do |sub|
        count = walk_inner(sub.klass, path + [sub.canonical], ancestors, count, max_paths, &block)
      end
      ancestors.delete(klass)
      count
    end
  end
end
