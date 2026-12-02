# frozen_string_literal: true

module ContextCacheable
  def cache(original_method_name)
    method_alias = "__#{original_method_name}__"
    alias_method method_alias, original_method_name

    define_method(original_method_name, &->(*args) {
      Rails.logger.info("cache: using key #{args.first}")
      Rails.cache.fetch(args.first, &->(_) { __send__(method_alias, *args) })
    })
  end
end
