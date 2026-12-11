using KernelEngine;
using KernelEngine.Sdk;
using Std;

internal struct GoalScored
{
    public bool LeftScored;
}

internal struct ServeRequested
{
    public bool Requested;
}

internal struct ScoreChanged
{
    public int Left;
    public int Right;
}

public unsafe struct Match
{
    public byte* ScoreSound;
    public float ScoreVolume;
    public Ke.ke_action_ref Launch;
    public int Left;
    public int Right;
    public bool Serving;
}

internal unsafe struct Paddle
{
    public Ke.ke_action_ref MoveAction;
    public float Speed;
    public float HalfHeight;
}

internal unsafe struct Controller
{
    public Ke.ke_action_ref Quit;
}

internal unsafe struct Menu
{
    public Ke.ke_action_ref Launch;
    public Ke.ke_action_ref Quit;
}

internal unsafe struct Ball
{
    public byte* HitSound;
    public float HitVolume;
    public float InitialSpeed;
    public Ke.ke_vec2 LastVelocity;
    public int Serves;
}

[InlineArray(3)]
internal struct ComponentFields3
{
    public Ke.ke_component_field Element;
}

[InlineArray(2)]
internal struct PartSlots2
{
    public Ke.ke_part_slot Element;
}

[InlineArray(2)]
internal struct ComponentFields2
{
    public Ke.ke_component_field Element;
}

[InlineArray(1)]
internal struct ComponentFields1
{
    public Ke.ke_component_field Element;
}

[InlineArray(2)]
internal struct Handlers2
{
    public Ke.ke_node_handler Element;
}

[InlineArray(3)]
internal struct Handlers3
{
    public Ke.ke_node_handler Element;
}

internal unsafe struct Game
{
    public Ke.ke_node_types* Types;
    public Ke.ke_sdk_parts Parts;
    public uint SoundType;
    public uint GoalScored;
    public uint ServeRequested;
    public uint ScoreChanged;
}

internal static unsafe class Pong
{
    const float FieldHalfWidth = 8.0f;
    const float FieldHalfHeight = 4.5f;
    const float WallHalfThickness = 0.25f;
    const float GoalLineMargin = 0.5f;
    const float ServeSpread = 0.6f;
    const string MenuScene = "res://scenes/Menu.scene.toml";
    const string MainScene = "res://scenes/Main.scene.toml";
    const string LaunchHint = "Press Space to launch";

    public static Game s_game;
    public static Match s_matchInitial = new Match { ScoreVolume = 1.0f, Serving = true };
    public static Controller s_controllerInitial = new Controller();
    public static Menu s_menuInitial = new Menu();
    public static Paddle s_paddleInitial = new Paddle { Speed = 7.0f, HalfHeight = 0.9f };
    public static Ball s_ballInitial = new Ball { HitVolume = 1.0f, InitialSpeed = 6.0f };
    public static ComponentFields3 s_matchFields;
    public static ComponentFields1 s_controllerFields;
    public static ComponentFields2 s_menuFields;
    public static Handlers3 s_handlers;
    public static Handlers2 s_boardHandlers;
    public static ComponentFields3 s_paddleFields;
    public static ComponentFields3 s_ballFields;

    public static Game* State() => (Game*)Unsafe.AsPointer(ref s_game);

    static Ke.ke_component_field Field(byte* name, Ke.ke_variant_type type, nuint offset, nuint size) =>
        new Ke.ke_component_field { name = name, type = type, offset = (uint)offset, size = (uint)size };

    static void CopyText(byte* destination, int capacity, byte* source)
    {
        int length = 0;
        while (length < capacity - 1 && source[length] != 0)
        {
            destination[length] = source[length];
            length++;
        }
        destination[length] = 0;
    }

    static void WriteDigits(byte* buffer, int capacity, int value)
    {
        byte* scratch = stackalloc byte[16];
        int count = 0;
        uint rest = (uint)(value < 0 ? -value : value);
        do
        {
            scratch[count++] = (byte)('0' + rest % 10);
            rest /= 10;
        }
        while (rest != 0 && count < 15);
        int at = 0;
        if (value < 0 && at < capacity - 1) buffer[at++] = (byte)'-';
        while (count > 0 && at < capacity - 1) buffer[at++] = scratch[--count];
        buffer[at] = 0;
    }

    static Ke.ke_result Status(Result<Void, ResultError> result) =>
        result.TryGet(out _, out ResultError error) ? Ke.ke_result.KE_OK : (Ke.ke_result)(uint)error;

    static void* Part(Ke.ke_node_ctx* raw, ulong node, uint id, nuint size) => raw->part(raw, node, id, size);

    static Ke.ke_result Play(Ke.ke_node_ctx* raw, Game* game, ulong parent, byte* path, float volume)
    {
        Ke.ke_sound_component sound = Ke.ke_sound_node_initial;
        CopyText(sound.path, Ke.KE_SOUND_MAX_PATH, path);
        sound.volume = volume;
        sound.playing = true;
        sound.release = Ke.ke_sound_release.KE_SOUND_RELEASE_WHEN_DONE;
        Ke.ke_node_component given = new Ke.ke_node_component { component = game->Parts.sound, data = &sound, size = (nuint)sizeof(Ke.ke_sound_component) };
        ulong node = 0;
        return raw->spawn(raw, game->SoundType, "Sound", parent, &given, 1, &node);
    }

    static void Show(Ke.ke_node_ctx* raw, Game* game, ulong parent, byte* child, byte* text)
    {
        ulong target = raw->child(raw, parent, child);
        var label = (Ke.ke_label_component*)Part(raw, target, game->Parts.label, (nuint)sizeof(Ke.ke_label_component));
        if (label != null) CopyText(label->text, Ke.KE_LABEL_MAX_TEXT, text);
    }

    static Ke.ke_result MatchUpdate(Ke.ke_node_ctx* raw, void* userData, float dt)
    {
        INodeCtx ctx = NodeCtxBridge.FromRaw(raw);
        Ke.ke_node_cursor cursor = default;
        var game = (Game*)userData;
        while (ctx.Next(out cursor))
        {
            var match = (Match*)cursor.fields;
            if (match->Serving && ctx.Pressed(in match->Launch))
            {
                match->Serving = false;
                var serve = new ServeRequested { Requested = true };
                Ke.ke_result raised = Status(ctx.Raise(game->ServeRequested, new ReadOnlySpan<byte>(&serve, sizeof(ServeRequested))));
                if (raised != Ke.ke_result.KE_OK) return raised;
            }
        }
        return Ke.ke_result.KE_OK;
    }

    static Ke.ke_result ControllerUpdate(Ke.ke_node_ctx* raw, void* userData, float dt)
    {
        INodeCtx ctx = NodeCtxBridge.FromRaw(raw);
        Ke.ke_node_cursor cursor = default;
        while (ctx.Next(out cursor))
        {
            var controller = (Controller*)cursor.fields;
            if (ctx.Pressed(in controller->Quit)) return Status(ctx.ChangeScene(MenuScene));
        }
        return Ke.ke_result.KE_OK;
    }

    static Ke.ke_result MatchOn(Ke.ke_node_ctx* raw, void* userData)
    {
        INodeCtx ctx = NodeCtxBridge.FromRaw(raw);
        Ke.ke_node_cursor cursor = default;
        var game = (Game*)userData;
        while (ctx.Next(out cursor))
        {
            var match = (Match*)cursor.fields;
            var goal = (GoalScored*)cursor.@event;
            if (goal->LeftScored) match->Left++;
            else match->Right++;
            match->Serving = true;
            var score = new ScoreChanged { Left = match->Left, Right = match->Right };
            Ke.ke_result raised = Status(ctx.Raise(game->ScoreChanged, new ReadOnlySpan<byte>(&score, sizeof(ScoreChanged))));
            if (raised == Ke.ke_result.KE_OK) raised = Play(raw, game, cursor.self, match->ScoreSound, match->ScoreVolume);
            if (raised != Ke.ke_result.KE_OK) return raised;
        }
        return Ke.ke_result.KE_OK;
    }

    static Ke.ke_result PaddleFixedUpdate(Ke.ke_node_ctx* raw, void* userData, float dt)
    {
        INodeCtx ctx = NodeCtxBridge.FromRaw(raw);
        Ke.ke_node_cursor cursor = default;
        var game = (Game*)userData;
        while (ctx.Next(out cursor))
        {
            var paddle = (Paddle*)cursor.fields;
            var body = (Ke.ke_kinematic_body2d_component*)Part(raw, cursor.self, game->Parts.kinematic_body2d, (nuint)sizeof(Ke.ke_kinematic_body2d_component));
            var pose = (Ke.ke_transform2d_component*)Part(raw, cursor.self, game->Parts.node2d, (nuint)sizeof(Ke.ke_transform2d_component));
            float vy = ctx.Axis(in paddle->MoveAction) * paddle->Speed;
            float maxY = FieldHalfHeight - WallHalfThickness - paddle->HalfHeight;
            if (vy > 0 && pose->position.y >= maxY) vy = 0;
            if (vy < 0 && pose->position.y <= -maxY) vy = 0;
            body->linear_velocity = new Ke.ke_vec2 { x = 0.0f, y = vy };
        }
        return Ke.ke_result.KE_OK;
    }

    static Ke.ke_result BallOn(Ke.ke_node_ctx* raw, void* userData)
    {
        INodeCtx ctx = NodeCtxBridge.FromRaw(raw);
        Ke.ke_node_cursor cursor = default;
        var game = (Game*)userData;
        while (ctx.Next(out cursor))
        {
            var ball = (Ball*)cursor.fields;
            var body = (Ke.ke_rigidbody2d_component*)Part(raw, cursor.self, game->Parts.rigidbody2d, (nuint)sizeof(Ke.ke_rigidbody2d_component));
            float dirX = ball->Serves % 2 == 0 ? 1.0f : -1.0f;
            ball->Serves++;
            float dirY = ((float)C.rand() / (float)C.RAND_MAX - 0.5f) * ServeSpread;
            float length = C.sqrtf(dirX * dirX + dirY * dirY);
            body->linear_velocity = new Ke.ke_vec2 { x = dirX / length * ball->InitialSpeed, y = dirY / length * ball->InitialSpeed };
            ball->LastVelocity = body->linear_velocity;
        }
        return Ke.ke_result.KE_OK;
    }

    static Ke.ke_result BallFixedUpdate(Ke.ke_node_ctx* raw, void* userData, float dt)
    {
        INodeCtx ctx = NodeCtxBridge.FromRaw(raw);
        Ke.ke_node_cursor cursor = default;
        var game = (Game*)userData;
        while (ctx.Next(out cursor))
        {
            var ball = (Ball*)cursor.fields;
            var body = (Ke.ke_rigidbody2d_component*)Part(raw, cursor.self, game->Parts.rigidbody2d, (nuint)sizeof(Ke.ke_rigidbody2d_component));
            var pose = (Ke.ke_transform2d_component*)Part(raw, cursor.self, game->Parts.node2d, (nuint)sizeof(Ke.ke_transform2d_component));
            bool bounced = ball->LastVelocity.x != 0 && (body->linear_velocity.x > 0) != (ball->LastVelocity.x > 0);
            ball->LastVelocity = body->linear_velocity;
            if (bounced)
            {
                Ke.ke_result played = Play(raw, game, cursor.self, ball->HitSound, ball->HitVolume);
                if (played != Ke.ke_result.KE_OK) return played;
            }

            bool leftScored = pose->position.x > FieldHalfWidth + GoalLineMargin;
            if (!leftScored && pose->position.x >= -FieldHalfWidth - GoalLineMargin) continue;
            pose->position = new Ke.ke_vec2 { x = 0.0f, y = 0.0f };
            body->linear_velocity = new Ke.ke_vec2 { x = 0.0f, y = 0.0f };
            ball->LastVelocity = new Ke.ke_vec2 { x = 0.0f, y = 0.0f };
            var goal = new GoalScored { LeftScored = leftScored };
            Ke.ke_result raised = Status(ctx.Raise(game->GoalScored, new ReadOnlySpan<byte>(&goal, sizeof(GoalScored))));
            if (raised != Ke.ke_result.KE_OK) return raised;
        }
        return Ke.ke_result.KE_OK;
    }

    static Ke.ke_result ScoreboardOnServe(Ke.ke_node_ctx* raw, void* userData)
    {
        INodeCtx ctx = NodeCtxBridge.FromRaw(raw);
        Ke.ke_node_cursor cursor = default;
        var game = (Game*)userData;
        while (ctx.Next(out cursor)) Show(raw, game, cursor.self, "ScoreHint", "");
        return Ke.ke_result.KE_OK;
    }

    static Ke.ke_result ScoreboardOnScore(Ke.ke_node_ctx* raw, void* userData)
    {
        INodeCtx ctx = NodeCtxBridge.FromRaw(raw);
        Ke.ke_node_cursor cursor = default;
        var game = (Game*)userData;
        byte* digits = stackalloc byte[16];
        while (ctx.Next(out cursor))
        {
            var score = (ScoreChanged*)cursor.@event;
            WriteDigits(digits, 16, score->Left);
            Show(raw, game, cursor.self, "ScoreLeft", digits);
            WriteDigits(digits, 16, score->Right);
            Show(raw, game, cursor.self, "ScoreRight", digits);
            Show(raw, game, cursor.self, "ScoreHint", LaunchHint);
        }
        return Ke.ke_result.KE_OK;
    }

    static Ke.ke_result MenuUpdate(Ke.ke_node_ctx* raw, void* userData, float dt)
    {
        INodeCtx ctx = NodeCtxBridge.FromRaw(raw);
        Ke.ke_node_cursor cursor = default;
        while (ctx.Next(out cursor))
        {
            var menu = (Menu*)cursor.fields;
            if (ctx.Pressed(in menu->Launch)) return Status(ctx.ChangeScene(MainScene));
            if (ctx.Pressed(in menu->Quit)) ctx.Exit();
        }
        return Ke.ke_result.KE_OK;
    }

    static Ke.ke_result MakeShape(Ke.ke_physics_2d* physics, byte* name, float halfWidth, float halfHeight, float friction)
    {
        var shape = new Ke.ke_shape_desc_2d
        {
            kind = Ke.ke_shape_kind_2d.KE_SHAPE_KIND_2D_BOX, half_extents = new Ke.ke_vec2 { x = halfWidth, y = halfHeight },
            friction = friction, bounciness = 1.0f, density = 1.0f,
        };
        Ke.ke_shape_set_2d set = default;
        return physics->create_shape_set(physics, name, &shape, 1, &set);
    }

    public static Ke.ke_result Register(Ke.ke_node_types* types, Ke.ke_physics_2d* physics)
    {
        Ke.ke_result shaped = MakeShape(physics, "pong.ball", 0.18f, 0.18f, 0.0f);
        if (shaped == Ke.ke_result.KE_OK) shaped = MakeShape(physics, "pong.paddle", 0.15f, 0.9f, 0.3f);
        if (shaped == Ke.ke_result.KE_OK) shaped = MakeShape(physics, "pong.wall", FieldHalfWidth, WallHalfThickness, 0.3f);
        if (shaped != Ke.ke_result.KE_OK) return shaped;
        s_game.Types = types;
        s_matchInitial.Launch.name = "Launch";
        s_controllerInitial.Quit.name = "Quit";
        s_menuInitial.Launch.name = "Launch";
        s_menuInitial.Quit.name = "Quit";
        Ke.ke_component_desc goalScored = new Ke.ke_component_desc { name = "pong.goal_scored", size = (nuint)sizeof(GoalScored), alignment = Ke.AlignOf<GoalScored>() };
        Ke.ke_component_desc serveRequested = new Ke.ke_component_desc { name = "pong.serve_requested", size = (nuint)sizeof(ServeRequested), alignment = Ke.AlignOf<ServeRequested>() };
        Ke.ke_component_desc scoreChanged = new Ke.ke_component_desc { name = "pong.score_changed", size = (nuint)sizeof(ScoreChanged), alignment = Ke.AlignOf<ScoreChanged>() };
        uint goalId = 0;
        uint serveId = 0;
        uint scoreId = 0;
        Ke.ke_result made = types->register_event(types, &goalScored, false, &goalId);
        if (made == Ke.ke_result.KE_OK) made = types->register_event(types, &serveRequested, false, &serveId);
        if (made == Ke.ke_result.KE_OK) made = types->register_event(types, &scoreChanged, false, &scoreId);
        s_game.GoalScored = goalId;
        s_game.ServeRequested = serveId;
        s_game.ScoreChanged = scoreId;
        if (made != Ke.ke_result.KE_OK) return made;
        made = Ke.ke_sdk_find_parts(types, (Ke.ke_sdk_parts*)Unsafe.AsPointer(ref s_game.Parts));
        if (made == Ke.ke_result.KE_OK) made = types->find_type(types, Ke.KE_COMPONENT_NAME_SOUND, (uint*)Unsafe.AsPointer(ref s_game.SoundType));
        if (made != Ke.ke_result.KE_OK) return made;

        s_matchFields[0] = Field("score_sound", Ke.ke_variant_type.KE_VARIANT_NAME, Ke.OffsetOf<Match>("ScoreSound"), (nuint)sizeof(byte*));
        s_matchFields[1] = Field("launch", Ke.ke_variant_type.KE_VARIANT_NAME, Ke.OffsetOf<Match>("Launch"), (nuint)sizeof(byte*));
        s_matchFields[2] = Field("score_volume", Ke.ke_variant_type.KE_VARIANT_FLOAT, Ke.OffsetOf<Match>("ScoreVolume"), sizeof(float));
        s_controllerFields[0] = Field("quit", Ke.ke_variant_type.KE_VARIANT_NAME, Ke.OffsetOf<Controller>("Quit"), (nuint)sizeof(byte*));
        s_menuFields[0] = Field("launch", Ke.ke_variant_type.KE_VARIANT_NAME, Ke.OffsetOf<Menu>("Launch"), (nuint)sizeof(byte*));
        s_menuFields[1] = Field("quit", Ke.ke_variant_type.KE_VARIANT_NAME, Ke.OffsetOf<Menu>("Quit"), (nuint)sizeof(byte*));
        s_paddleFields[0] = Field("move_action", Ke.ke_variant_type.KE_VARIANT_NAME, Ke.OffsetOf<Paddle>("MoveAction"), (nuint)sizeof(byte*));
        s_paddleFields[1] = Field("speed", Ke.ke_variant_type.KE_VARIANT_FLOAT, Ke.OffsetOf<Paddle>("Speed"), sizeof(float));
        s_paddleFields[2] = Field("half_height", Ke.ke_variant_type.KE_VARIANT_FLOAT, Ke.OffsetOf<Paddle>("HalfHeight"), sizeof(float));
        s_ballFields[0] = Field("hit_sound", Ke.ke_variant_type.KE_VARIANT_NAME, Ke.OffsetOf<Ball>("HitSound"), (nuint)sizeof(byte*));
        s_ballFields[1] = Field("hit_volume", Ke.ke_variant_type.KE_VARIANT_FLOAT, Ke.OffsetOf<Ball>("HitVolume"), sizeof(float));
        s_ballFields[2] = Field("initial_speed", Ke.ke_variant_type.KE_VARIANT_FLOAT, Ke.OffsetOf<Ball>("InitialSpeed"), sizeof(float));

        s_handlers[0] = new Ke.ke_node_handler { @event = "pong.goal_scored", on = &MatchOn, size = (nuint)sizeof(GoalScored) };
        s_handlers[1] = new Ke.ke_node_handler { @event = "pong.serve_requested", on = &BallOn, size = (nuint)sizeof(ServeRequested) };
        s_handlers[2] = new Ke.ke_node_handler { @event = "pong.score_changed", on = &ScoreboardOnScore, size = (nuint)sizeof(ScoreChanged) };
        Ke.ke_node_handler* handlers = (Ke.ke_node_handler*)Unsafe.AsPointer(ref s_handlers);
        void* user = State();
        Ke.ke_node_type_desc* descs = stackalloc Ke.ke_node_type_desc[6];
        descs[0] = new Ke.ke_node_type_desc
        {
            name = "pong.match", fields_size = (nuint)sizeof(Match), fields_alignment = Ke.AlignOf<Match>(),
            fields = (Ke.ke_component_field*)Unsafe.AsPointer(ref s_matchFields), field_count = 3,
            initial = Unsafe.AsPointer(ref s_matchInitial), initial_size = (nuint)sizeof(Match),
            update = &MatchUpdate, handlers = &handlers[0], handler_count = 1, user_data = user,
        };
        descs[1] = new Ke.ke_node_type_desc
        {
            name = "pong.paddle", fields_size = (nuint)sizeof(Paddle), fields_alignment = Ke.AlignOf<Paddle>(),
            fields = (Ke.ke_component_field*)Unsafe.AsPointer(ref s_paddleFields), field_count = 3,
            initial = Unsafe.AsPointer(ref s_paddleInitial), initial_size = (nuint)sizeof(Paddle),
            with = Ke.KinematicBody2dNodeWith(), with_count = Ke.KinematicBody2dNodeWithCount(), fixed_update = &PaddleFixedUpdate, user_data = user,
        };
        descs[2] = new Ke.ke_node_type_desc
        {
            name = "pong.ball", fields_size = (nuint)sizeof(Ball), fields_alignment = Ke.AlignOf<Ball>(),
            fields = (Ke.ke_component_field*)Unsafe.AsPointer(ref s_ballFields), field_count = 3,
            initial = Unsafe.AsPointer(ref s_ballInitial), initial_size = (nuint)sizeof(Ball),
            with = Ke.Rigidbody2dNodeWith(), with_count = Ke.Rigidbody2dNodeWithCount(), fixed_update = &BallFixedUpdate,
            handlers = &handlers[1], handler_count = 1, user_data = user,
        };
        s_boardHandlers[0] = new Ke.ke_node_handler { @event = "pong.score_changed", on = &ScoreboardOnScore, size = (nuint)sizeof(ScoreChanged) };
        s_boardHandlers[1] = new Ke.ke_node_handler { @event = "pong.serve_requested", on = &ScoreboardOnServe, size = (nuint)sizeof(ServeRequested) };
        descs[3] = new Ke.ke_node_type_desc { name = "pong.scoreboard", handlers = (Ke.ke_node_handler*)Unsafe.AsPointer(ref s_boardHandlers), handler_count = 2, user_data = user };
        descs[4] = new Ke.ke_node_type_desc
        {
            name = "pong.controller", fields_size = (nuint)sizeof(Controller), fields_alignment = Ke.AlignOf<Controller>(),
            fields = (Ke.ke_component_field*)Unsafe.AsPointer(ref s_controllerFields), field_count = 1,
            initial = Unsafe.AsPointer(ref s_controllerInitial), initial_size = (nuint)sizeof(Controller),
            update = &ControllerUpdate, user_data = user,
        };
        descs[5] = new Ke.ke_node_type_desc
        {
            name = "pong.menu_controller", fields_size = (nuint)sizeof(Menu), fields_alignment = Ke.AlignOf<Menu>(),
            fields = (Ke.ke_component_field*)Unsafe.AsPointer(ref s_menuFields), field_count = 2,
            initial = Unsafe.AsPointer(ref s_menuInitial), initial_size = (nuint)sizeof(Menu),
            update = &MenuUpdate, user_data = user,
        };
        for (int i = 0; i < 6; i++)
        {
            uint type = (uint)KernelEngine.Api.ComponentInvalid;
            Ke.ke_result registered = types->register_type(types, &descs[i], &type);
            if (registered != Ke.ke_result.KE_OK) return registered;
        }
        return Ke.ke_result.KE_OK;
    }
}
