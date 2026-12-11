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
    public fixed byte ScoreSound[Ke.KE_SOUND_MAX_PATH];
    public float ScoreVolume;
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

internal unsafe struct Ball
{
    public fixed byte HitSound[Ke.KE_SOUND_MAX_PATH];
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

internal unsafe struct Game
{
    public Ke.ke_node_types* Types;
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
    public static Paddle s_paddleInitial = new Paddle { Speed = 7.0f, HalfHeight = 0.9f };
    public static Ball s_ballInitial = new Ball { HitVolume = 1.0f, InitialSpeed = 6.0f };
    public static ComponentFields2 s_matchFields;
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

    static Ke.ke_result Play(INodeCtx ctx, ulong parent, byte* path, float volume)
    {
        Ke.ke_sound_component sound = Ke.ke_sound_node_initial;
        CopyText(sound.path, Ke.KE_SOUND_MAX_PATH, path);
        sound.volume = volume;
        sound.playing = true;
        sound.release = Ke.ke_sound_release.KE_SOUND_RELEASE_WHEN_DONE;
        return Status(KernelEngine.Api.SdkSpawn(ctx, parent, Ke.KE_COMPONENT_NAME_SOUND, "Sound", new ReadOnlySpan<byte>(&sound, sizeof(Ke.ke_sound_component))));
    }

    static void Show(INodeCtx ctx, ulong parent, CString child, byte* text)
    {
        var label = (Ke.ke_label_component*)Ke.ke_sdk_get(NodeCtxBridge.RawTable(ctx), ctx.Child(parent, child), Ke.KE_COMPONENT_NAME_LABEL);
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
            if (ctx.PressedNamed("Quit")) return Status(ctx.ChangeScene(MenuScene));
            if (match->Serving && ctx.PressedNamed("Launch"))
            {
                match->Serving = false;
                var serve = new ServeRequested { Requested = true };
                Ke.ke_result raised = Status(ctx.Raise(game->ServeRequested, new ReadOnlySpan<byte>(&serve, sizeof(ServeRequested))));
                if (raised != Ke.ke_result.KE_OK) return raised;
            }
        }
        return Ke.ke_result.KE_OK;
    }

    static Ke.ke_result MatchOn(Ke.ke_node_ctx* raw, void* userData, float dt)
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
            if (raised == Ke.ke_result.KE_OK) raised = Play(ctx, cursor.self, match->ScoreSound, match->ScoreVolume);
            if (raised != Ke.ke_result.KE_OK) return raised;
        }
        return Ke.ke_result.KE_OK;
    }

    static Ke.ke_result PaddleFixedUpdate(Ke.ke_node_ctx* raw, void* userData, float dt)
    {
        INodeCtx ctx = NodeCtxBridge.FromRaw(raw);
        Ke.ke_node_cursor cursor = default;
        while (ctx.Next(out cursor))
        {
            var paddle = (Paddle*)cursor.fields;
            var body = (Ke.ke_kinematic_body2d_component*)Ke.ke_sdk_get(NodeCtxBridge.RawTable(ctx), cursor.self, Ke.KE_COMPONENT_NAME_KINEMATIC_BODY2D);
            var pose = (Ke.ke_transform2d_component*)Ke.ke_sdk_get(NodeCtxBridge.RawTable(ctx), cursor.self, Ke.KE_COMPONENT_NAME_TRANSFORM2D);
            float vy = ctx.Axis(ref paddle->MoveAction) * paddle->Speed;
            float maxY = FieldHalfHeight - WallHalfThickness - paddle->HalfHeight;
            if (vy > 0 && pose->position.y >= maxY) vy = 0;
            if (vy < 0 && pose->position.y <= -maxY) vy = 0;
            body->linear_velocity = new Ke.ke_vec2 { x = 0.0f, y = vy };
        }
        return Ke.ke_result.KE_OK;
    }

    static Ke.ke_result BallOn(Ke.ke_node_ctx* raw, void* userData, float dt)
    {
        INodeCtx ctx = NodeCtxBridge.FromRaw(raw);
        Ke.ke_node_cursor cursor = default;
        while (ctx.Next(out cursor))
        {
            var ball = (Ball*)cursor.fields;
            var body = (Ke.ke_rigidbody2d_component*)Ke.ke_sdk_get(NodeCtxBridge.RawTable(ctx), cursor.self, Ke.KE_COMPONENT_NAME_RIGIDBODY2D);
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
            var body = (Ke.ke_rigidbody2d_component*)Ke.ke_sdk_get(NodeCtxBridge.RawTable(ctx), cursor.self, Ke.KE_COMPONENT_NAME_RIGIDBODY2D);
            var pose = (Ke.ke_transform2d_component*)Ke.ke_sdk_get(NodeCtxBridge.RawTable(ctx), cursor.self, Ke.KE_COMPONENT_NAME_TRANSFORM2D);
            bool bounced = ball->LastVelocity.x != 0 && (body->linear_velocity.x > 0) != (ball->LastVelocity.x > 0);
            ball->LastVelocity = body->linear_velocity;
            if (bounced)
            {
                Ke.ke_result played = Play(ctx, cursor.self, ball->HitSound, ball->HitVolume);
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

    static Ke.ke_result ScoreboardOn(Ke.ke_node_ctx* raw, void* userData, float dt)
    {
        INodeCtx ctx = NodeCtxBridge.FromRaw(raw);
        Ke.ke_node_cursor cursor = default;
        var game = (Game*)userData;
        byte* digits = stackalloc byte[16];
        while (ctx.Next(out cursor))
        {
            if (cursor.event_type == game->ServeRequested)
            {
                Show(ctx, cursor.self, "ScoreHint", "");
                continue;
            }
            var score = (ScoreChanged*)cursor.@event;
            WriteDigits(digits, 16, score->Left);
            Show(ctx, cursor.self, "ScoreLeft", digits);
            WriteDigits(digits, 16, score->Right);
            Show(ctx, cursor.self, "ScoreRight", digits);
            Show(ctx, cursor.self, "ScoreHint", LaunchHint);
        }
        return Ke.ke_result.KE_OK;
    }

    static Ke.ke_result MenuUpdate(Ke.ke_node_ctx* raw, void* userData, float dt)
    {
        INodeCtx ctx = NodeCtxBridge.FromRaw(raw);
        Ke.ke_node_cursor cursor = default;
        while (ctx.Next(out cursor))
        {
            if (ctx.PressedNamed("Launch")) return Status(ctx.ChangeScene(MainScene));
            if (ctx.PressedNamed("Quit")) ctx.Exit();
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
        Ke.ke_component_desc goalScored = new Ke.ke_component_desc { name = "pong.goal_scored", size = (nuint)sizeof(GoalScored), alignment = Ke.AlignOf<GoalScored>() };
        Ke.ke_component_desc serveRequested = new Ke.ke_component_desc { name = "pong.serve_requested", size = (nuint)sizeof(ServeRequested), alignment = Ke.AlignOf<ServeRequested>() };
        Ke.ke_component_desc scoreChanged = new Ke.ke_component_desc { name = "pong.score_changed", size = (nuint)sizeof(ScoreChanged), alignment = Ke.AlignOf<ScoreChanged>() };
        uint goalId = 0;
        uint serveId = 0;
        uint scoreId = 0;
        Ke.ke_result made = types->register_event(types, &goalScored, &goalId);
        if (made == Ke.ke_result.KE_OK) made = types->register_event(types, &serveRequested, &serveId);
        if (made == Ke.ke_result.KE_OK) made = types->register_event(types, &scoreChanged, &scoreId);
        s_game.GoalScored = goalId;
        s_game.ServeRequested = serveId;
        s_game.ScoreChanged = scoreId;
        if (made != Ke.ke_result.KE_OK) return made;

        s_matchFields[0] = Field("score_sound", Ke.ke_variant_type.KE_VARIANT_STRING, Ke.OffsetOf<Match>("ScoreSound"), Ke.KE_SOUND_MAX_PATH);
        s_matchFields[1] = Field("score_volume", Ke.ke_variant_type.KE_VARIANT_FLOAT, Ke.OffsetOf<Match>("ScoreVolume"), sizeof(float));
        s_paddleFields[0] = Field("move_action", Ke.ke_variant_type.KE_VARIANT_STRING, Ke.OffsetOf<Paddle>("MoveAction"), Ke.KE_ACTION_NAME_MAX);
        s_paddleFields[1] = Field("speed", Ke.ke_variant_type.KE_VARIANT_FLOAT, Ke.OffsetOf<Paddle>("Speed"), sizeof(float));
        s_paddleFields[2] = Field("half_height", Ke.ke_variant_type.KE_VARIANT_FLOAT, Ke.OffsetOf<Paddle>("HalfHeight"), sizeof(float));
        s_ballFields[0] = Field("hit_sound", Ke.ke_variant_type.KE_VARIANT_STRING, Ke.OffsetOf<Ball>("HitSound"), Ke.KE_SOUND_MAX_PATH);
        s_ballFields[1] = Field("hit_volume", Ke.ke_variant_type.KE_VARIANT_FLOAT, Ke.OffsetOf<Ball>("HitVolume"), sizeof(float));
        s_ballFields[2] = Field("initial_speed", Ke.ke_variant_type.KE_VARIANT_FLOAT, Ke.OffsetOf<Ball>("InitialSpeed"), sizeof(float));

        uint goal = s_game.GoalScored;
        uint serve = s_game.ServeRequested;
        uint score = s_game.ScoreChanged;
        uint* matchEvents = stackalloc uint[1] { goal };
        uint* ballEvents = stackalloc uint[1] { serve };
        uint* boardEvents = stackalloc uint[2] { score, serve };
        void* user = State();
        Ke.ke_node_type_desc* descs = stackalloc Ke.ke_node_type_desc[5];
        descs[0] = new Ke.ke_node_type_desc
        {
            name = "pong.match", fields_size = (nuint)sizeof(Match), fields_alignment = Ke.AlignOf<Match>(),
            fields = (Ke.ke_component_field*)Unsafe.AsPointer(ref s_matchFields), field_count = 2,
            initial = Unsafe.AsPointer(ref s_matchInitial), initial_size = (nuint)sizeof(Match),
            update = &MatchUpdate, events = matchEvents, event_count = 1, on = &MatchOn, user_data = user,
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
            events = ballEvents, event_count = 1, on = &BallOn, user_data = user,
        };
        descs[3] = new Ke.ke_node_type_desc { name = "pong.scoreboard", events = boardEvents, event_count = 2, on = &ScoreboardOn, user_data = user };
        descs[4] = new Ke.ke_node_type_desc { name = "pong.menu_controller", update = &MenuUpdate, user_data = user };
        for (int i = 0; i < 5; i++)
        {
            uint type = (uint)KernelEngine.Api.ComponentInvalid;
            Ke.ke_result registered = types->register_type(types, &descs[i], &type);
            if (registered != Ke.ke_result.KE_OK) return registered;
        }
        return Ke.ke_result.KE_OK;
    }
}
