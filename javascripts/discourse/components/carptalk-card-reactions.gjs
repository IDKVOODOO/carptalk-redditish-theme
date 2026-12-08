import Component from "@glimmer/component";
import { cached, tracked } from "@glimmer/tracking";
import { action } from "@ember/object";
import { on } from "@ember/modifier";
import { service } from "@ember/service";
import getURL from "discourse/lib/get-url";
import icon from "discourse/helpers/d-icon";
import reactionEmoji from "discourse/plugins/discourse-reactions/discourse/helpers/discourse-reactions-emoji";
import UsersMenu from "discourse/plugins/discourse-reactions/discourse/components/discourse-reactions-users-menu";
import ReactionActions from "discourse/plugins/discourse-reactions/discourse/components/discourse-reactions-actions";

// Keep anonymous reaction data through list refreshes that omit it.
// Bounded cache; never cache authenticated reaction state globally.
const anonymousData = new Map();
function rememberAnonymous(id, data) {
  anonymousData.delete(id);
  anonymousData.set(id, data);
  if (anonymousData.size > 300) {
    anonymousData.delete(anonymousData.keys().next().value);
  }
}

// Native reaction controls expect mutable, reactive post-shaped data.
class CardReactionData {
  @tracked reactions;
  @tracked reaction_users_count;
  @tracked current_user_reaction;
  @tracked current_user_used_main_reaction;
  @tracked likeAction;

  constructor(data, topic) {
    this.id = data.id;
    this.user_id = data.user_id;
    this.yours = data.yours;
    this.topic = topic;
    this.topic_id = topic.id;
    this.post_number = 1;
    this.reactions = (data.reactions ?? []).map(r => ({ ...r }));
    this.reaction_users_count = data.reaction_users_count ?? 0;
    this.current_user_reaction = data.current_user_reaction ? { ...data.current_user_reaction } : null;
    this.current_user_used_main_reaction = data.current_user_used_main_reaction;
    this.likeAction = { ...data.likeAction };
  }
}


export default class CardLike extends Component {
  @service currentUser;
  @service menu;
  @service appEvents;



  constructor() {
    super(...arguments);
    this.appEvents.on("discourse-reactions:reaction-toggled", this, "updatePost");
  }

  willDestroy() {
    this.appEvents.off("discourse-reactions:reaction-toggled", this, "updatePost");
    super.willDestroy(...arguments);
  }

  @cached
  get post() {
    const topic = this.args.topic;
    const id = String(topic.id);
    let data = topic.op_reactions_data;
    if (!this.currentUser) {
      if (data?.id && data.likeAction) {
        rememberAnonymous(id, data);
      } else {
        data = anonymousData.get(id);
      }
    }
    return data?.id && data.likeAction ? new CardReactionData(data, topic) : null;
  }

  updatePost({ post } = {}) {
    const target = this.post;
    if (!post || !target || String(post.id) !== String(target.id)) { return; }
    if (post === target) { return; }
    for (const key of ["reactions", "reaction_users_count", "current_user_reaction", "current_user_used_main_reaction", "likeAction"]) {
      if (Object.prototype.hasOwnProperty.call(post, key)) { target[key] = post[key]; }
    }
  }

  get ownPost() {
    return this.post?.yours === true || (
      this.currentUser?.id != null && this.post?.user_id != null &&
      String(this.currentUser.id) === String(this.post.user_id)
    );
  }

  get count() {
    return this.post?.reaction_users_count ?? this.post?.like_count ?? 0;
  }

  get topTwo() {
    return [...(this.post?.reactions ?? [])].filter(r => r.count > 0).sort((a,b) => b.count-a.count).slice(0,2);
  }
  loginUrl = getURL("/login");

  @action
  stopCard(event) { event.stopPropagation(); }

  @action
  showUsers(event) {
    event.stopPropagation();
    this.menu.show(event.currentTarget, {
      identifier: "discourse-reactions-users-menu", component: UsersMenu,
      modalForMobile: true, closeOnScroll: true, placement: "bottom",
      arrow: true, offset: 8, data: { post: this.post },
    });
  }

  <template>
    {{#if this.post}}
      <div class="ct-card-like-group" {{on "click" this.stopCard}}>
        {{#if this.currentUser}}
          {{#if this.post}}
            {{#unless this.ownPost}}
              <div class="ct-card-like-pill" {{on "click" this.stopCard}}>
                <ReactionActions @post={{this.post}} @position="redditish-feed" />
              </div>
            {{/unless}}
          {{/if}}
        {{else}}
          <div class="ct-card-like-pill">
            <a href={{this.loginUrl}} aria-label="Log in to like">{{icon "heart"}} Like</a>
          </div>
        {{/if}}
        {{#if this.post}}
          {{#if this.count}}
          <button type="button" class="ct-card-reactions"
            aria-label="See who reacted" aria-haspopup="dialog"
            {{on "click" this.showUsers}}>
            <span class="ct-card-total">{{this.count}}</span>
            {{#each this.topTwo as |reaction|}}{{reactionEmoji reaction.id}}{{/each}}
          </button>
          {{else if this.ownPost}}
            <span class="ct-no-likes">No likes yet</span>
          {{/if}}
        {{/if}}
      </div>
    {{/if}}
  </template>
}
