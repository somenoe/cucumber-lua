Given /^there is no step matching "(.*)"$/ do |pattern|
  expect(lua_step_definitions_path).not_to have_file_content(pattern)
end

Given /^the following step definitions:$/ do |step_defs_lua_code|
  append_to_file lua_step_definitions_path, step_defs_lua_code
end

Then /^the server should respond as follows:$/ do |table|
  connect_to_wire_server do |socket|
    table.hashes.each do |hash|
      socket.puts hash["request"]
      expected_json = JSON.parse(hash["response"].gsub("\n", "\\n"))
      actual_json = JSON.parse(socket.gets.strip)
      expect(actual_json).to eq(expected_json)
    end
  end
end
