# District 300m — experimental visual branch

Base: realistic-mobile (bedea617a475b808a83b73f4ca1a3cee0a168462). Main, Godot and Unity branches are untouched.
A new authored 300 × 300 m street layout contains 77 building footprints, 165 connected driving segments and 15 landscaped courtyard polygons. Footprints were checked for overlaps and conservative road clearance before committing. Java gameplay and the existing vehicle set are retained.
The district workflow downloads CC0 Poly Haven photos and a real tree mesh, checks source hashes, simplifies to two LODs and caps embedded image sizes. It fails on asset import errors or excessive mesh complexity rather than silently packaging missing source content.
The existing Java diffuse renderer is not a complete PBR pipeline. Buildings still use extruded footprints, facade photographs and existing optional models; cars are unchanged. The tree alpha material, import compatibility, gameplay and memory need runtime validation. No visual or performance result is claimed before the emulator job runs. A green build alone is not visual acceptance.
