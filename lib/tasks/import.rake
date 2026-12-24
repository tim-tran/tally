namespace :import do
  desc "Import an orders file: FILE=path, or the file on standard input named by FILE_NAME"
  task orders: :environment do
    path = ENV["FILE"]
    if path
      abort "No such file: #{path}" unless File.file?(path)
      content = File.read(path)
      file_name = File.basename(path)
    else
      # Without this, the task would wait for the file to be typed in.
      abort "Give FILE=path, or send the file on standard input" if $stdin.tty?
      content = $stdin.read
      file_name = ENV.fetch("FILE_NAME", "standard input")
    end

    importer = Importers.import(kind: "orders", content: content, file_name: file_name)
    if importer.errors.empty?
      count = importer.import.row_count
      puts "Imported #{count} #{"order".pluralize(count)} from #{file_name}."
    else
      warn "Nothing was imported from #{file_name}, because:"
      importer.errors.each { |error| warn "  #{error}" }
      exit 1
    end
  end
end
