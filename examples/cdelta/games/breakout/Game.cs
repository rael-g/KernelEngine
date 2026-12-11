using KernelEngine;
using KernelEngine.Sdk;
using Std;

internal struct BrickSpawned
{
    public bool Spawned;
}

internal struct BrickBroken
{
    public int Points;
}

internal struct BallLost
{
    public bool Lost;
}

internal struct LevelStarted
{
    public int Number;
}

internal struct GameWon
{
    public bool Won;
}

internal struct ServeRequested
{
    public bool Requested;
}

internal struct ScoreChanged
{
    public int Score;
    public int Lives;
    public int Level;
    public int State;
}

internal struct Match
{
    public int Lives;
    public int Score;
    public int Level;
    public int State;
}

internal unsafe struct Paddle
{
    public Ke.ke_action_ref MoveAction;
    public float Speed;
    public float HalfWidth;
}

internal struct Ball
{
    public float InitialSpeed;
    public bool Waiting;
    public int Serves;
}

internal struct Brick
{
    public int Points;
    public bool Broken;
}

internal unsafe struct Level
{
    public int Number;
    public fixed byte NextScene[Breakout.PathMax];
    public int BricksLeft;
}

[InlineArray(1)]
internal struct ComponentFields1
{
    public Ke.ke_component_field Element;
}

[InlineArray(2)]
internal struct ComponentFields2
{
    public Ke.ke_component_field Element;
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

[InlineArray(7)]
internal struct NodeTypeDescs
{
    public Ke.ke_node_type_desc Element;
}

internal struct Game
{
    public uint CollisionEnter;
    public uint BrickSpawned;
    public uint BrickBroken;
    public uint BallLost;
    public uint LevelStarted;
    public uint GameWon;
    public uint ServeRequested;
    public uint ScoreChanged;
}

internal static unsafe class Breakout
{
    public const int PathMax = 128;
    public const int StateServing = 0;
    public const int StatePlaying = 1;
    public const int StateGameOver = 2;
    public const int StateWon = 3;
    const float FieldHalfWidth = 7.5f;
    const float WallHalfThickness = 0.25f;
    const float WallSideHalfHeight = 5.25f;
    const float WallTopHalfWidth = 8.0f;
    const float BallRadius = 0.15f;
    const float PaddleHalfWidth = 1.0f;
    const float PaddleHalfHeight = 0.15f;
    const float BrickHalfWidth = 0.9f;
    const float BrickHalfHeight = 0.2f;
    const float BallRestHeight = 0.3f;
    const float LostY = -5.3f;
    const float ServeSpread = 0.3f;
    const int LabelMax = 32;
    const string MenuScene = "res://scenes/Menu.scene.toml";
    const string MainScene = "res://scenes/Main.scene.toml";

    public static Game s_game;
    public static Match s_matchInitial = new Match { Lives = 3 };
    public static Paddle s_paddleInitial = new Paddle { Speed = 10.0f, HalfWidth = PaddleHalfWidth };
    public static Ball s_ballInitial = new Ball { InitialSpeed = 8.0f, Waiting = true };
    public static Brick s_brickInitial = new Brick { Points = 10 };
    public static Level s_levelInitial = new Level { Number = 1 };
    public static ComponentFields1 s_matchFields;
    public static ComponentFields3 s_paddleFields;
    public static ComponentFields1 s_ballFields;
    public static ComponentFields1 s_brickFields;
    public static ComponentFields2 s_levelFields;
    public static NodeTypeDescs s_descs;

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

    static Ke.ke_result Status(Result<Void, ResultError> result) =>
        result.TryGet(out _, out ResultError error) ? Ke.ke_result.KE_OK : (Ke.ke_result)(uint)error;

    static Ke.ke_result Raise<T>(INodeCtx ctx, uint @event, T* data) where T : unmanaged =>
        Status(ctx.Raise(@event, new ReadOnlySpan<byte>(data, sizeof(T))));

    static void* Get(INodeCtx ctx, ulong node, byte* component) => Ke.ke_sdk_get(NodeCtxBridge.RawTable(ctx), node, component);

    static ulong FindNode(INodeCtx ctx, ulong parent, CString name)
    {
        ulong found = ctx.Child(parent, name);
        for (ulong c = ctx.FirstChild(parent); found == 0 && c != 0; c = ctx.NextSibling(c))
            found = FindNode(ctx, c, name);
        return found;
    }

    static ulong RootOf(INodeCtx ctx, ulong node)
    {
        for (ulong up = ctx.Parent(node); up != 0; up = ctx.Parent(node)) node = up;
        return node;
    }

    static void Show(INodeCtx ctx, ulong parent, CString child, byte* text)
    {
        var label = (Ke.ke_label_component*)Get(ctx, ctx.Child(parent, child), Ke.KE_COMPONENT_NAME_LABEL);
        if (label != null) CopyText(label->text, Ke.KE_LABEL_MAX_TEXT, text);
    }

    static byte* Hint(int state)
    {
        if (state == StateServing) return "Press Space to launch";
        if (state == StateGameOver) return "Game over - Escape to leave";
        if (state == StateWon) return "You win - Escape to leave";
        return "";
    }

    static Ke.ke_result Announce(INodeCtx ctx, Game* game, Match* match)
    {
        var changed = new ScoreChanged { Score = match->Score, Lives = match->Lives, Level = match->Level, State = match->State };
        return Raise(ctx, game->ScoreChanged, &changed);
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
            if (match->State == StateServing && ctx.PressedNamed("Launch"))
            {
                match->State = StatePlaying;
                var serve = new ServeRequested { Requested = true };
                Ke.ke_result raised = Raise(ctx, game->ServeRequested, &serve);
                if (raised == Ke.ke_result.KE_OK) raised = Announce(ctx, game, match);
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
            if (cursor.event_type == game->BrickBroken)
            {
                match->Score += ((BrickBroken*)cursor.@event)->Points;
            }
            else if (cursor.event_type == game->BallLost)
            {
                match->Lives--;
                match->State = match->Lives > 0 ? StateServing : StateGameOver;
            }
            else if (cursor.event_type == game->LevelStarted)
            {
                match->Level = ((LevelStarted*)cursor.@event)->Number;
                match->State = StateServing;
            }
            else if (cursor.event_type == game->GameWon)
            {
                match->State = StateWon;
            }
            Ke.ke_result raised = Announce(ctx, game, match);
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
            var body = (Ke.ke_kinematic_body2d_component*)Get(ctx, cursor.self, Ke.KE_COMPONENT_NAME_KINEMATIC_BODY2D);
            var pose = (Ke.ke_transform2d_component*)Get(ctx, cursor.self, Ke.KE_COMPONENT_NAME_TRANSFORM2D);
            float vx = ctx.Axis(ref paddle->MoveAction) * paddle->Speed;
            float maxX = FieldHalfWidth - paddle->HalfWidth;
            if (vx > 0 && pose->position.x >= maxX) vx = 0;
            if (vx < 0 && pose->position.x <= -maxX) vx = 0;
            body->linear_velocity = new Ke.ke_vec2 { x = vx, y = 0.0f };
        }
        return Ke.ke_result.KE_OK;
    }

    static Ke.ke_result BallOn(Ke.ke_node_ctx* raw, void* userData, float dt)
    {
        INodeCtx ctx = NodeCtxBridge.FromRaw(raw);
        Ke.ke_node_cursor cursor = default;
        var game = (Game*)userData;
        while (ctx.Next(out cursor))
        {
            var ball = (Ball*)cursor.fields;
            if (cursor.event_type == game->LevelStarted)
            {
                ball->Waiting = true;
                continue;
            }
            var body = (Ke.ke_rigidbody2d_component*)Get(ctx, cursor.self, Ke.KE_COMPONENT_NAME_RIGIDBODY2D);
            float dirX = (ball->Serves % 2 == 0 ? 1.0f : -1.0f) * ServeSpread;
            float length = C.sqrtf(dirX * dirX + 1.0f);
            ball->Serves++;
            ball->Waiting = false;
            body->linear_velocity = new Ke.ke_vec2 { x = dirX / length * ball->InitialSpeed, y = ball->InitialSpeed / length };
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
            var body = (Ke.ke_rigidbody2d_component*)Get(ctx, cursor.self, Ke.KE_COMPONENT_NAME_RIGIDBODY2D);
            var pose = (Ke.ke_transform2d_component*)Get(ctx, cursor.self, Ke.KE_COMPONENT_NAME_TRANSFORM2D);
            if (ball->Waiting)
            {
                ulong paddle = FindNode(ctx, RootOf(ctx, cursor.self), "Paddle");
                var rest = (Ke.ke_transform2d_component*)Get(ctx, paddle, Ke.KE_COMPONENT_NAME_TRANSFORM2D);
                if (rest != null) pose->position = new Ke.ke_vec2 { x = rest->position.x, y = rest->position.y + BallRestHeight + BallRadius };
                body->linear_velocity = new Ke.ke_vec2 { x = 0.0f, y = 0.0f };
                continue;
            }
            if (pose->position.y >= LostY) continue;
            ball->Waiting = true;
            var lost = new BallLost { Lost = true };
            Ke.ke_result raised = Raise(ctx, game->BallLost, &lost);
            if (raised != Ke.ke_result.KE_OK) return raised;
        }
        return Ke.ke_result.KE_OK;
    }

    static Ke.ke_result BrickReady(Ke.ke_node_ctx* raw, void* userData, float dt)
    {
        INodeCtx ctx = NodeCtxBridge.FromRaw(raw);
        Ke.ke_node_cursor cursor = default;
        var game = (Game*)userData;
        while (ctx.Next(out cursor))
        {
            var spawned = new BrickSpawned { Spawned = true };
            Ke.ke_result raised = Raise(ctx, game->BrickSpawned, &spawned);
            if (raised != Ke.ke_result.KE_OK) return raised;
        }
        return Ke.ke_result.KE_OK;
    }

    static Ke.ke_result BrickOn(Ke.ke_node_ctx* raw, void* userData, float dt)
    {
        INodeCtx ctx = NodeCtxBridge.FromRaw(raw);
        Ke.ke_node_cursor cursor = default;
        var game = (Game*)userData;
        while (ctx.Next(out cursor))
        {
            var brick = (Brick*)cursor.fields;
            if (brick->Broken) continue;
            brick->Broken = true;
            var broken = new BrickBroken { Points = brick->Points };
            Ke.ke_result raised = Status(ctx.Destroy(cursor.self));
            if (raised == Ke.ke_result.KE_OK) raised = Raise(ctx, game->BrickBroken, &broken);
            if (raised != Ke.ke_result.KE_OK) return raised;
        }
        return Ke.ke_result.KE_OK;
    }

    static Ke.ke_result LevelReady(Ke.ke_node_ctx* raw, void* userData, float dt)
    {
        INodeCtx ctx = NodeCtxBridge.FromRaw(raw);
        Ke.ke_node_cursor cursor = default;
        var game = (Game*)userData;
        while (ctx.Next(out cursor))
        {
            var level = (Level*)cursor.fields;
            var started = new LevelStarted { Number = level->Number };
            Ke.ke_result raised = Raise(ctx, game->LevelStarted, &started);
            if (raised != Ke.ke_result.KE_OK) return raised;
        }
        return Ke.ke_result.KE_OK;
    }

    static Ke.ke_result LevelOn(Ke.ke_node_ctx* raw, void* userData, float dt)
    {
        INodeCtx ctx = NodeCtxBridge.FromRaw(raw);
        Ke.ke_node_cursor cursor = default;
        var game = (Game*)userData;
        while (ctx.Next(out cursor))
        {
            var level = (Level*)cursor.fields;
            if (cursor.event_type == game->BrickSpawned)
            {
                level->BricksLeft++;
                continue;
            }
            if (--level->BricksLeft != 0) continue;
            if (level->NextScene[0] != 0) return Status(ctx.ChangeScene(new CString { Pointer = level->NextScene }));
            var won = new GameWon { Won = true };
            Ke.ke_result raised = Raise(ctx, game->GameWon, &won);
            if (raised != Ke.ke_result.KE_OK) return raised;
        }
        return Ke.ke_result.KE_OK;
    }

    static Ke.ke_result HudOn(Ke.ke_node_ctx* raw, void* userData, float dt)
    {
        INodeCtx ctx = NodeCtxBridge.FromRaw(raw);
        Ke.ke_node_cursor cursor = default;
        byte* text = stackalloc byte[LabelMax];
        while (ctx.Next(out cursor))
        {
            var changed = (ScoreChanged*)cursor.@event;
            C.snprintf(text, LabelMax, "Score %d", __arglist(changed->Score));
            Show(ctx, cursor.self, "Score", text);
            C.snprintf(text, LabelMax, "Lives %d", __arglist(changed->Lives));
            Show(ctx, cursor.self, "Lives", text);
            C.snprintf(text, LabelMax, "Level %d", __arglist(changed->Level));
            Show(ctx, cursor.self, "Level", text);
            Show(ctx, cursor.self, "Hint", Hint(changed->State));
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

    static Ke.ke_result MakeShape(IPhysics2d physics, CString name, Ke.ke_shape_kind_2d kind, float halfWidth, float halfHeight, float radius)
    {
        var shape = new Ke.ke_shape_desc_2d
        {
            kind = kind, half_extents = new Ke.ke_vec2 { x = halfWidth, y = halfHeight }, radius = radius,
            friction = 0.0f, bounciness = 1.0f, density = 1.0f,
        };
        return physics.CreateShapeSet(name, new ReadOnlySpan<Ke.ke_shape_desc_2d>(&shape, 1)).TryGet(out _, out ResultError error) ? Ke.ke_result.KE_OK : (Ke.ke_result)(uint)error;
    }

    static Ke.ke_result MakeShapes(IPhysics2d physics)
    {
        Ke.ke_result made = MakeShape(physics, "breakout.ball", Ke.ke_shape_kind_2d.KE_SHAPE_KIND_2D_CIRCLE, 0.0f, 0.0f, BallRadius);
        if (made == Ke.ke_result.KE_OK) made = MakeShape(physics, "breakout.paddle", Ke.ke_shape_kind_2d.KE_SHAPE_KIND_2D_BOX, PaddleHalfWidth, PaddleHalfHeight, 0.0f);
        if (made == Ke.ke_result.KE_OK) made = MakeShape(physics, "breakout.brick", Ke.ke_shape_kind_2d.KE_SHAPE_KIND_2D_BOX, BrickHalfWidth, BrickHalfHeight, 0.0f);
        if (made == Ke.ke_result.KE_OK) made = MakeShape(physics, "breakout.wall_side", Ke.ke_shape_kind_2d.KE_SHAPE_KIND_2D_BOX, WallHalfThickness, WallSideHalfHeight, 0.0f);
        if (made == Ke.ke_result.KE_OK) made = MakeShape(physics, "breakout.wall_top", Ke.ke_shape_kind_2d.KE_SHAPE_KIND_2D_BOX, WallTopHalfWidth, WallHalfThickness, 0.0f);
        return made;
    }

    static Ke.ke_result RegisterEvent<T>(INodeTypes types, CString name, uint* id) where T : unmanaged
    {
        var desc = new Ke.ke_component_desc { name = name.Pointer, size = (nuint)sizeof(T), alignment = Ke.AlignOf<T>() };
        if (!types.RegisterEvent(in desc).TryGet(out uint registered, out ResultError error)) return (Ke.ke_result)(uint)error;
        *id = registered;
        return Ke.ke_result.KE_OK;
    }

    public static Ke.ke_result Register(INodeTypes types, IPhysics2d physics)
    {
        Ke.ke_result made = MakeShapes(physics);
        if (made != Ke.ke_result.KE_OK) return made;
        Game* game = State();
        if (!types.FindComponent(Ke.KE_PHYSICS_EVENT_COLLISION_ENTER).TryGet(out uint collision, out ResultError missing)) return (Ke.ke_result)(uint)missing;
        game->CollisionEnter = collision;
        made = RegisterEvent<BrickSpawned>(types, "breakout.brick_spawned", &game->BrickSpawned);
        if (made == Ke.ke_result.KE_OK) made = RegisterEvent<BrickBroken>(types, "breakout.brick_broken", &game->BrickBroken);
        if (made == Ke.ke_result.KE_OK) made = RegisterEvent<BallLost>(types, "breakout.ball_lost", &game->BallLost);
        if (made == Ke.ke_result.KE_OK) made = RegisterEvent<LevelStarted>(types, "breakout.level_started", &game->LevelStarted);
        if (made == Ke.ke_result.KE_OK) made = RegisterEvent<GameWon>(types, "breakout.game_won", &game->GameWon);
        if (made == Ke.ke_result.KE_OK) made = RegisterEvent<ServeRequested>(types, "breakout.serve_requested", &game->ServeRequested);
        if (made == Ke.ke_result.KE_OK) made = RegisterEvent<ScoreChanged>(types, "breakout.score_changed", &game->ScoreChanged);
        if (made != Ke.ke_result.KE_OK) return made;

        s_matchFields[0] = Field("lives", Ke.ke_variant_type.KE_VARIANT_INT, Ke.OffsetOf<Match>("Lives"), sizeof(int));
        s_paddleFields[0] = Field("move_action", Ke.ke_variant_type.KE_VARIANT_STRING, Ke.OffsetOf<Paddle>("MoveAction"), Ke.KE_ACTION_NAME_MAX);
        s_paddleFields[1] = Field("speed", Ke.ke_variant_type.KE_VARIANT_FLOAT, Ke.OffsetOf<Paddle>("Speed"), sizeof(float));
        s_paddleFields[2] = Field("half_width", Ke.ke_variant_type.KE_VARIANT_FLOAT, Ke.OffsetOf<Paddle>("HalfWidth"), sizeof(float));
        s_ballFields[0] = Field("initial_speed", Ke.ke_variant_type.KE_VARIANT_FLOAT, Ke.OffsetOf<Ball>("InitialSpeed"), sizeof(float));
        s_brickFields[0] = Field("points", Ke.ke_variant_type.KE_VARIANT_INT, Ke.OffsetOf<Brick>("Points"), sizeof(int));
        s_levelFields[0] = Field("number", Ke.ke_variant_type.KE_VARIANT_INT, Ke.OffsetOf<Level>("Number"), sizeof(int));
        s_levelFields[1] = Field("next_scene", Ke.ke_variant_type.KE_VARIANT_STRING, Ke.OffsetOf<Level>("NextScene"), PathMax);

        uint* matchEvents = stackalloc uint[4] { game->BrickBroken, game->BallLost, game->LevelStarted, game->GameWon };
        uint* ballEvents = stackalloc uint[2] { game->ServeRequested, game->LevelStarted };
        uint* brickEvents = stackalloc uint[1] { game->CollisionEnter };
        uint* levelEvents = stackalloc uint[2] { game->BrickSpawned, game->BrickBroken };
        uint* hudEvents = stackalloc uint[1] { game->ScoreChanged };
        void* user = game;
        s_descs[0] = new Ke.ke_node_type_desc
        {
            name = "breakout.match", fields_size = (nuint)sizeof(Match), fields_alignment = Ke.AlignOf<Match>(),
            fields = (Ke.ke_component_field*)Unsafe.AsPointer(ref s_matchFields), field_count = 1,
            initial = Unsafe.AsPointer(ref s_matchInitial), initial_size = (nuint)sizeof(Match),
            update = &MatchUpdate, events = matchEvents, event_count = 4, on = &MatchOn, user_data = user,
        };
        s_descs[1] = new Ke.ke_node_type_desc
        {
            name = "breakout.paddle", fields_size = (nuint)sizeof(Paddle), fields_alignment = Ke.AlignOf<Paddle>(),
            fields = (Ke.ke_component_field*)Unsafe.AsPointer(ref s_paddleFields), field_count = 3,
            initial = Unsafe.AsPointer(ref s_paddleInitial), initial_size = (nuint)sizeof(Paddle),
            with = Ke.KinematicBody2dNodeWith(), with_count = Ke.KinematicBody2dNodeWithCount(), fixed_update = &PaddleFixedUpdate, user_data = user,
        };
        s_descs[2] = new Ke.ke_node_type_desc
        {
            name = "breakout.ball", fields_size = (nuint)sizeof(Ball), fields_alignment = Ke.AlignOf<Ball>(),
            fields = (Ke.ke_component_field*)Unsafe.AsPointer(ref s_ballFields), field_count = 1,
            initial = Unsafe.AsPointer(ref s_ballInitial), initial_size = (nuint)sizeof(Ball),
            with = Ke.Rigidbody2dNodeWith(), with_count = Ke.Rigidbody2dNodeWithCount(), fixed_update = &BallFixedUpdate,
            events = ballEvents, event_count = 2, on = &BallOn, user_data = user,
        };
        s_descs[3] = new Ke.ke_node_type_desc
        {
            name = "breakout.brick", fields_size = (nuint)sizeof(Brick), fields_alignment = Ke.AlignOf<Brick>(),
            fields = (Ke.ke_component_field*)Unsafe.AsPointer(ref s_brickFields), field_count = 1,
            initial = Unsafe.AsPointer(ref s_brickInitial), initial_size = (nuint)sizeof(Brick),
            with = Ke.StaticBody2dNodeWith(), with_count = Ke.StaticBody2dNodeWithCount(), ready = &BrickReady,
            events = brickEvents, event_count = 1, on = &BrickOn, user_data = user,
        };
        s_descs[4] = new Ke.ke_node_type_desc
        {
            name = "breakout.level", fields_size = (nuint)sizeof(Level), fields_alignment = Ke.AlignOf<Level>(),
            fields = (Ke.ke_component_field*)Unsafe.AsPointer(ref s_levelFields), field_count = 2,
            initial = Unsafe.AsPointer(ref s_levelInitial), initial_size = (nuint)sizeof(Level),
            ready = &LevelReady, events = levelEvents, event_count = 2, on = &LevelOn, user_data = user,
        };
        s_descs[5] = new Ke.ke_node_type_desc { name = "breakout.hud", events = hudEvents, event_count = 1, on = &HudOn, user_data = user };
        s_descs[6] = new Ke.ke_node_type_desc { name = "breakout.menu_controller", update = &MenuUpdate, user_data = user };
        for (int i = 0; i < 7; i++)
        {
            if (!types.RegisterType(in s_descs[i]).TryGet(out _, out ResultError error)) return (Ke.ke_result)(uint)error;
        }
        return Ke.ke_result.KE_OK;
    }
}
