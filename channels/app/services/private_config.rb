class PrivateConfig
  class Error < StandardError; end

  def self.read(path, name)
    value = nil
    pattern = /\A\s*(?:export\s+)?#{Regexp.escape(name)}\s*=/
    assignment = /\A\s*(?:export\s+)?#{Regexp.escape(name)}\s*=\s*(?:"([^"\r\n]*)"|'([^'\r\n]*)'|([^\s#]*))\s*(?:#.*)?\z/
    File.foreach(path) do |line|
      next unless line.match?(pattern)

      raise Error, "#{name} is defined more than once in the private configuration file." unless value.nil?
      match = line.match(assignment)
      raise Error, "#{name} has an invalid format in the private configuration file." unless match
      value = match.captures.compact.first
    end
    value
  rescue Errno::ENOENT
    nil
  rescue Errno::EACCES, Errno::EISDIR
    raise Error, "Unable to read the private configuration file for #{name}."
  end
end
