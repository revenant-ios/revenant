import AppIntents

let person = Person()
print("fullName:", person.$fullName.title.key, person.$fullName.isOptional)
print("nick:", person.$nick.title.key, person.$nick.isOptional)
print("count:", person.$count.title.key, person.$count.isOptional)
print("label:", person.$label.title.key, person.$label.isOptional)
