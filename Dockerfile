# The game server (rooms, accounts, leaderboard). Needs DATA_URL and DATA_KEY at run time; PORT is optional.
FROM debian:bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ca-certificates curl unzip libfontconfig1 \
	&& rm -rf /var/lib/apt/lists/*
# Same version as the game: online play needs matching rules and calls.
RUN curl -fsSL -o /tmp/godot.zip https://github.com/godotengine/godot/releases/download/4.8-stable/Godot_v4.8-stable_linux.x86_64.zip \
	&& unzip -q /tmp/godot.zip -d /tmp && mv /tmp/Godot_v4.8-stable_linux.x86_64 /usr/local/bin/godot && rm /tmp/godot.zip
RUN useradd -m game
COPY --chown=game . /app
USER game
WORKDIR /app
CMD ["godot", "--headless", "--path", "/app", "--", "--server"]
