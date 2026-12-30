defmodule PanWeb.Category do
  use PanWeb, :model
  alias Pan.{Repo, Search}
  alias PanWeb.{Category, CategoryMapping, Community, Follow, Like}
  alias PanWeb.Live.Icon

  schema "categories" do
    field(:title, :string)
    field(:title_translations, :map, default: %{})
    field(:full_text, :boolean, default: false)
    # on Apple Podcasts' current list, see Pan.AppleCategories
    field(:apple, :boolean, default: false)
    # Tabler icon name and Catppuccin accent name, see colors/0
    field(:icon, :string)
    field(:color, :string)

    has_many(:children, PanWeb.Category, foreign_key: :parent_id, preload_order: [asc: :title])
    has_one(:community, Community)

    belongs_to(:parent, PanWeb.Category)

    many_to_many(:podcasts, PanWeb.Podcast,
      join_through: "categories_podcasts",
      on_replace: :delete
    )

    timestamps()
  end

  @colors ~w(rosewater flamingo pink mauve red maroon peach yellow green teal sky sapphire blue
              lavender)

  def colors, do: @colors

  def changeset(struct, params \\ %{}) do
    struct
    |> cast(params, [:title, :parent_id, :full_text, :apple, :icon, :color])
    |> validate_required([:title])
    |> validate_change(:icon, fn :icon, icon ->
      if Icon.exists?(icon), do: [], else: [icon: "is not a Tabler icon"]
    end)
    |> validate_inclusion(:color, @colors)
  end

  def like(category_id, user_id) do
    like =
      Repo.get_by(Like,
        enjoyer_id: user_id,
        category_id: category_id
      )

    case like do
      nil ->
        %Like{enjoyer_id: user_id, category_id: category_id}
        |> Repo.insert()

      like ->
        {:ok, Repo.delete!(like)}
    end
  end

  def follow(category_id, user_id) do
    follow =
      Repo.get_by(Follow,
        follower_id: user_id,
        category_id: category_id
      )

    case follow do
      nil ->
        %Follow{follower_id: user_id, category_id: category_id}
        |> Repo.insert()

      follow ->
        {:ok, Repo.delete!(follow)}
    end
  end

  def follower_mailboxes(category_id) do
    from(l in Follow,
      where: l.category_id == ^category_id,
      select: [:follower_id]
    )
    |> Repo.all()
    |> Enum.map(fn user -> "mailboxes:" <> Integer.to_string(user.follower_id) end)
  end

  def likes(id) do
    from(l in Like, where: l.category_id == ^id)
    |> Repo.aggregate(:count)
    |> Integer.to_string()
  end

  def follows(id) do
    from(l in Follow, where: l.category_id == ^id)
    |> Repo.aggregate(:count)
    |> Integer.to_string()
  end

  def tree do
    from(c in Category,
      order_by: :title,
      preload: [children: :children],
      where: is_nil(c.parent_id),
      select: [:id, :title, :icon, :color, children: [:id, :title, :icon]]
    )
    |> Repo.all()
  end

  # Public category list only — communities get their own dedicated
  # /communities section now, so their categories (and any parent left with no
  # remaining children once its community-only children are hidden) don't show
  # up here. Other consumers of tree/0 (e.g. the admin category merge tool)
  # still need to see every category, so this is a separate function rather
  # than a filter inside tree/0 itself.
  def public_tree do
    community_category_ids =
      from(c in Community, select: c.category_id)
      |> Repo.all()
      |> MapSet.new()

    tree()
    |> Enum.reject(&MapSet.member?(community_category_ids, &1.id))
    |> Enum.flat_map(fn category ->
      had_children = category.children != []

      visible_children =
        Enum.reject(category.children, &MapSet.member?(community_category_ids, &1.id))

      if had_children and visible_children == [] do
        []
      else
        [%{category | children: visible_children}]
      end
    end)
  end

  # id => color for every category: a top level category's own, a
  # subcategory's parent's (backlog.md #439)
  @doc """
  Sets (or with an empty text removes) the category's title in `locale`
  (#585) and reloads the cached translations.
  """
  def put_translation(id, locale, text) do
    category = Repo.get!(Category, id)
    translations = put_or_drop(category.title_translations, locale, text)

    # full_text: false re-pushes the search document with the translations
    # (#569, Pan.Job.PushMissingSearchIndex)
    category
    |> Ecto.Changeset.change(title_translations: translations, full_text: false)
    |> Repo.update!()

    PanWeb.Translations.refresh()
  end

  defp put_or_drop(translations, locale, text) do
    case String.trim(text || "") do
      "" -> Map.delete(translations, locale)
      trimmed -> Map.put(translations, locale, trimmed)
    end
  end

  @doc "Categories with their parent's title, for the translations page (#585)."
  def translation_list do
    from(c in Category,
      left_join: p in assoc(c, :parent),
      order_by: [asc: coalesce(p.title, c.title), asc: not is_nil(c.parent_id), asc: c.title],
      select: %{
        id: c.id,
        title: c.title,
        parent_title: p.title,
        translations: c.title_translations
      }
    )
    |> Repo.all()
  end

  def color_map do
    from(c in Category,
      left_join: p in assoc(c, :parent),
      select: {c.id, coalesce(p.color, c.color)}
    )
    |> Repo.all()
    |> Map.new()
  end

  def icon_map do
    from(c in Category, where: not is_nil(c.icon), select: {c.id, c.icon})
    |> Repo.all()
    |> Map.new()
  end

  def stats_tree do
    from(c in Category,
      order_by: :title,
      where: is_nil(c.parent_id),
      preload: [children: :children],
      preload: [:podcasts, children: :podcasts],
      select: [
        :id,
        :title,
        :icon,
        :color,
        podcasts: :id,
        children: [:id, :title, :icon, podcasts: :id]
      ]
    )
    |> Repo.all()
  end

  def has_community?(id) do
    from(Community,
      where: [category_id: ^id],
      select: [:id]
    )
    |> Repo.one()
    |> is_nil()
    |> Kernel.not()
  end

  def get_with_children_and_parent(id) do
    from(c in Category,
      where: [id: ^id],
      left_join: children in assoc(c, :children),
      left_join: p in assoc(c, :parent),
      order_by: children.title,
      preload: [parent: p, children: children],
      select: [:id, :title, children: [:id, :title], parent: [:id, :title]]
    )
    |> Repo.one()
  end

  def get_by_id(id) do
    Repo.get!(Category, id)
  end

  def get_by_id_with_parent(id) do
    Category
    |> Repo.get!(id)
    |> Repo.preload(:parent)
  end

  @doc """
  The other categories with the same title as category `id` (case and
  surrounding spaces ignored), as `{id, podcast count}`, most podcasts first.
  """
  def same_title_candidates(id) do
    from(c in Category,
      join: s in Category,
      on: fragment("lower(trim(?))", s.title) == fragment("lower(trim(?))", c.title),
      left_join: cp in "categories_podcasts",
      on: cp.category_id == c.id,
      where: s.id == ^id and c.id != ^id,
      group_by: c.id,
      select: {c.id, count(cp.podcast_id)},
      order_by: [desc: count(cp.podcast_id), asc: c.id]
    )
    |> Repo.all()
  end

  @doc """
  All categories sharing their title with another one (case and surrounding
  spaces ignored), as `{id, best?}`, best being the one with the most
  podcasts of its title (the lower id on a tie).
  """
  def namesakes do
    Repo.query!("""
    SELECT id, rank = 1 FROM (
      SELECT c.id,
        count(*) OVER (PARTITION BY lower(trim(c.title))) AS namesakes,
        row_number() OVER (
          PARTITION BY lower(trim(c.title))
          ORDER BY (SELECT count(*) FROM categories_podcasts cp WHERE cp.category_id = c.id) DESC, c.id
        ) AS rank
      FROM categories c
    ) ranked
    WHERE namesakes > 1
    """).rows
    |> Enum.map(fn [id, best?] -> {id, best?} end)
  end

  @doc "Category id => number of podcasts directly in it (not in subcategories)."
  def podcast_counts do
    from(cp in "categories_podcasts",
      group_by: cp.category_id,
      select: {cp.category_id, count(cp.podcast_id)}
    )
    |> Repo.all()
    |> Map.new()
  end

  @doc "Ids of categories whose title has no letter (blank, \"0\"), to be merged by hand."
  def no_title_ids do
    from(c in Category, where: fragment("? !~ '[[:alpha:]]'", c.title), select: c.id)
    |> Repo.all()
    |> MapSet.new()
  end

  @doc "Ids of categories with nothing attached, safe to delete."
  def empty_ids do
    from(c in empty_query(), select: c.id)
    |> Repo.all()
    |> MapSet.new()
  end

  # Apple Podcasts' current categories (Pan.AppleCategories) are the target
  # of the clean-up, so they stay where they are.
  @apple_message "Apple categories can't be deleted, merged away or moved."

  @doc "Ids of the categories on Apple Podcasts' current list."
  def apple_ids do
    from(c in Category, where: c.apple, select: c.id) |> Repo.all() |> MapSet.new()
  end

  defp apple?(id), do: Repo.exists?(from(c in Category, where: c.id == ^id and c.apple))

  def delete_empty(id) do
    if apple?(id), do: {:error, @apple_message}, else: do_delete_empty(id)
  end

  defp do_delete_empty(id) do
    case Repo.one(from(c in empty_query(), where: c.id == ^id)) do
      nil ->
        {:error,
         "Only categories without podcasts, subcategories, follows, likes and community can be deleted."}

      category ->
        Repo.delete!(category)
        Search.Category.delete_index(id)
        :ok
    end
  end

  # no podcasts, subcategories, follows, likes or community, and not an
  # Apple category
  defp empty_query do
    from(c in Category,
      as: :category,
      where:
        not c.apple and
          not exists(
            from(cp in "categories_podcasts",
              where: cp.category_id == parent_as(:category).id,
              select: 1
            )
          ) and
          not exists(
            from(ch in Category, where: ch.parent_id == parent_as(:category).id, select: 1)
          ) and
          not exists(
            from(f in Follow, where: f.category_id == parent_as(:category).id, select: 1)
          ) and
          not exists(from(l in Like, where: l.category_id == parent_as(:category).id, select: 1)) and
          not exists(
            from(co in Community, where: co.category_id == parent_as(:category).id, select: 1)
          )
    )
  end

  # The tree shows three levels (see tree/0), so a move must not go deeper.
  @max_depth 3

  @doc """
  Makes category `id` (with its subcategories) a subcategory of `parent_id`.
  Search docs only carry category ids and titles, so nothing is re-indexed.
  """
  def move_into(id, id), do: {:error, "A category can't be moved into itself."}

  def move_into(id, parent_id) do
    category = Repo.get!(Category, id)
    ancestor_ids = ancestor_ids(parent_id)

    cond do
      category.apple ->
        {:error, @apple_message}

      category.parent_id == parent_id ->
        {:error, "The category is already a subcategory there."}

      id in ancestor_ids ->
        {:error, "A category can't be moved into one of its own subcategories."}

      length(ancestor_ids) + height(id) > @max_depth ->
        {:error, "That would make the tree deeper than #{@max_depth} levels."}

      has_child_titled?(parent_id, category.title) ->
        {:error, "The target has a subcategory with that title already, merge instead."}

      true ->
        category |> Ecto.Changeset.change(parent_id: parent_id) |> Repo.update!()
        :ok
    end
  end

  # [id, its parent's id, ...] up to the top level
  defp ancestor_ids(nil), do: []

  defp ancestor_ids(id),
    do: [
      id | ancestor_ids(Repo.one!(from(c in Category, where: c.id == ^id, select: c.parent_id)))
    ]

  # levels of the subtree below and including category `id`
  defp height(id) do
    from(c in Category, where: c.parent_id == ^id, select: c.id)
    |> Repo.all()
    |> Enum.map(&height/1)
    |> Enum.max(fn -> 0 end)
    |> Kernel.+(1)
  end

  defp has_child_titled?(parent_id, title) do
    from(c in Category,
      where:
        c.parent_id == ^parent_id and
          fragment("lower(trim(?))", c.title) == ^String.downcase(String.trim(title))
    )
    |> Repo.exists?()
  end

  def merge(id, id), do: {:error, "A category can't be merged into itself."}

  # A community is unique per category and carries moderators, curators,
  # curations and followers, so two of them can't be merged automatically.
  def merge(from_id, to_id) do
    cond do
      apple?(from_id) ->
        {:error, @apple_message <> " Merge the other one into it instead."}

      Community.get_by_category_id(from_id) && Community.get_by_category_id(to_id) ->
        {:error, "Both categories have a community, merge the communities first."}

      true ->
        do_merge(from_id, to_id)
    end
  end

  defp do_merge(from_id, to_id) do
    moved_podcast_ids = Search.Category.podcast_ids(from_id)

    from(f in Follow, where: f.category_id == ^from_id)
    |> Repo.update_all(set: [category_id: to_id])

    from(l in Like, where: l.category_id == ^from_id)
    |> Repo.update_all(set: [category_id: to_id])

    already_in_to_ids =
      from(r in "categories_podcasts",
        where: r.category_id == ^to_id,
        select: [r.podcast_id]
      )
      |> Repo.all()

    from(r in "categories_podcasts",
      where:
        r.category_id == ^from_id and
          r.podcast_id not in ^already_in_to_ids
    )
    |> Repo.update_all(set: [category_id: to_id])

    from(r in "categories_podcasts",
      where:
        r.category_id == ^from_id and
          r.podcast_id in ^already_in_to_ids
    )
    |> Repo.delete_all()

    from(c in Category, where: c.parent_id == ^from_id)
    |> Repo.update_all(set: [parent_id: to_id])

    from(c in Community, where: c.category_id == ^from_id)
    |> Repo.update_all(set: [category_id: to_id])

    merged = Repo.get!(Category, from_id) |> Repo.preload(:parent)
    record_mapping(merged, Repo.get!(Category, to_id) |> Repo.preload(:parent))
    CategoryMapping.repoint(from_id, to_id)
    Repo.delete!(merged)

    Search.Category.delete_index(from_id)
    Search.Category.update_index(to_id)

    # their docs still list the deleted category
    Search.Category.reset_podcasts(moved_podcast_ids)
    :ok
  end

  # Feeds using the merged category's names land in the target from now on
  # (Pan.Parser.Category). Names the target has itself need no mapping, nor
  # does a blank title (the parser skips those).
  defp record_mapping(from, to) do
    from_names = {names_key(from.parent), names_key(from)}

    unless from_names == {names_key(to.parent), names_key(to)} or names_key(from) == "" do
      CategoryMapping.put(from.parent && from.parent.title, from.title, to.id)
    end
  end

  defp names_key(nil), do: ""
  defp names_key(%Category{title: nil}), do: ""
  defp names_key(%Category{title: title}), do: title |> String.trim() |> String.downcase()
end
